#include "budslink.hpp"

#include <qdbusargument.h>
#include <qdbusconnection.h>
#include <qdbusextratypes.h>
#include <qdbuspendingcall.h>
#include <qdbuspendingreply.h>
#include <qdbusservicewatcher.h>
#include <qdir.h>
#include <qfile.h>
#include <qfileinfo.h>
#include <qfilesystemwatcher.h>
#include <qjsondocument.h>
#include <qjsonobject.h>
#include <qloggingcategory.h>
#include <qregularexpression.h>
#include <qtimer.h>

#include <functional>

namespace {

Q_LOGGING_CATEGORY(lcBudsLink, "caelestia.services.budslink", QtInfoMsg)

} // namespace

namespace caelestia::shell::services {

using Qt::StringLiterals::operator""_s;

namespace {

const QString k_service = u"io.github.maniacx.BudsLink"_s;
const QString k_managerPath = u"/io/github/maniacx/BudsLink"_s;
const QString k_managerIface = u"io.github.maniacx.BudsLink.DeviceManager"_s;
const QString k_deviceIface = u"io.github.maniacx.BudsLink.Device"_s;
const QString k_propsIface = u"org.freedesktop.DBus.Properties"_s;
const QString k_clientId = u"caend"_s;
// BudsLink drops a holder after 135s without HoldService and documents 120s as the client interval
constexpr int k_heartbeatMs = 120 * 1000;

QVariantMap parseJson(const QVariant& v) {
    return QJsonDocument::fromJson(v.toString().toUtf8()).object().toVariantMap();
}

// Async call on BudsLink; onReply (optional) runs with the finished call, then the watcher deletes itself
void callAsync(QObject* ctx, const QString& path, const QString& iface, const QString& method, const QVariantList& args,
    bool autoStart, const std::function<void(const QDBusPendingCall&)>& onReply = {}) {
    auto msg = QDBusMessage::createMethodCall(k_service, path, iface, method);
    msg.setArguments(args);
    msg.setAutoStartService(autoStart);
    // NOLINTBEGIN(clang-analyzer-cplusplus.NewDeleteLeaks) watcher is parented and self-deletes
    const auto* watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(msg), ctx);
    QObject::connect(watcher, &QDBusPendingCallWatcher::finished, ctx, [onReply](QDBusPendingCallWatcher* self) {
        if (onReply)
            onReply(*self);
        self->deleteLater();
    });
}

// NOLINTEND(clang-analyzer-cplusplus.NewDeleteLeaks)

} // namespace

BudsLink::BudsLink(QObject* parent)
    : QObject(parent)
    , m_heartbeat(new QTimer(this)) {
    auto bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) {
        qCWarning(lcBudsLink) << "No session bus, BudsLink unavailable";
        return;
    }

    bus.connect(k_service, k_managerPath, k_managerIface, u"DeviceAdded"_s, this, SLOT(onDeviceAdded(QDBusObjectPath)));
    bus.connect(
        k_service, k_managerPath, k_managerIface, u"DeviceRemoved"_s, this, SLOT(onDeviceRemoved(QDBusObjectPath)));
    // Empty path = every device object
    bus.connect(
        k_service, QString(), k_propsIface, u"PropertiesChanged"_s, this, SLOT(onPropertiesChanged(QDBusMessage)));

    m_watcher = new QDBusServiceWatcher(
        k_service, bus, QDBusServiceWatcher::WatchForRegistration | QDBusServiceWatcher::WatchForUnregistration, this);
    connect(m_watcher, &QDBusServiceWatcher::serviceRegistered, this, [this] {
        // BudsLink (re)started: our old hold died with it
        if (m_active)
            hold();
        reload();
        watchLog(); // the log dir may only exist once BudsLink has run
    });
    connect(m_watcher, &QDBusServiceWatcher::serviceUnregistered, this, &BudsLink::clear);

    m_heartbeat->setInterval(k_heartbeatMs);
    connect(m_heartbeat, &QTimer::timeout, this, &BudsLink::hold);

    m_logPath = QDir::homePath() + u"/.var/app/io.github.maniacx.BudsLink/.local/state/log/runtime.log"_s;
    m_logWatcher = new QFileSystemWatcher(this);
    connect(m_logWatcher, &QFileSystemWatcher::fileChanged, this, &BudsLink::readLog);
    // Rotation moves runtime.log away and the next write recreates it
    connect(m_logWatcher, &QFileSystemWatcher::directoryChanged, this, [this] {
        watchLog();
        readLog();
    });
    watchLog();

    reload();
}

BudsLink::~BudsLink() {
    if (m_active)
        release();
}

void BudsLink::setActive(bool active) {
    if (m_active == active)
        return;
    m_active = active;
    emit activeChanged();

    if (active) {
        hold();
        m_heartbeat->start();
    } else {
        m_heartbeat->stop();
        release();
    }
}

QVariantList BudsLink::devices() const {
    QVariantList list;
    list.reserve(m_order.size());
    for (const auto& path : m_order) {
        const auto& d = m_devices[path];
        list << QVariantMap{
            { u"path"_s, path },
            { u"alias"_s, d.alias },
            { u"config"_s, d.config },
            { u"state"_s, d.state },
        };
    }
    return list;
}

void BudsLink::uiAction(const QString& path, const QString& action, int value) {
    if (!m_devices.contains(path))
        return;
    callAsync(this, path, k_deviceIface, u"UiAction"_s, { action, value }, false, [action](const QDBusPendingCall& c) {
        if (c.isError())
            qCWarning(lcBudsLink) << "UiAction" << action << "failed:" << c.error().message();
    });
}

void BudsLink::hold() {
    // Auto-start: this is what launches BudsLink in the background (it is DBusActivatable)
    callAsync(this, k_managerPath, k_managerIface, u"HoldService"_s, { k_clientId }, true);
}

void BudsLink::release() {
    callAsync(this, k_managerPath, k_managerIface, u"ReleaseService"_s, { k_clientId }, false);
}

void BudsLink::reload() {
    callAsync(this, k_managerPath, k_managerIface, u"ListDevices"_s, {}, false, [this](const QDBusPendingCall& c) {
        const QDBusPendingReply<QList<QDBusObjectPath>> reply = c;
        if (reply.isError()) {
            clear();
            return;
        }
        setAvailable(true);
        const auto paths = reply.value();
        for (const auto& p : paths)
            loadDevice(p.path());
    });
}

void BudsLink::clear() {
    setAvailable(false);
    if (m_inEarKnown) {
        m_inEarKnown = false;
        emit inEarChanged();
    }
    if (m_order.isEmpty())
        return;
    m_order.clear();
    m_devices.clear();
    emit devicesChanged();
}

void BudsLink::setAvailable(bool available) {
    if (m_available == available)
        return;
    m_available = available;
    emit availableChanged();
}

void BudsLink::loadDevice(const QString& path) {
    callAsync(this, path, k_propsIface, u"GetAll"_s, { k_deviceIface }, false, [this, path](const QDBusPendingCall& c) {
        const QDBusPendingReply<QVariantMap> reply = c;
        if (reply.isError()) {
            qCWarning(lcBudsLink) << "Failed to read device" << path << reply.error().message();
            return;
        }
        const auto props = reply.value();
        if (!m_order.contains(path))
            m_order << path;
        m_devices.insert(path, {
                                   .alias = props.value(u"Alias"_s).toString(),
                                   .config = parseJson(props.value(u"Config"_s)),
                                   .state = parseJson(props.value(u"State"_s)),
                               });
        emit devicesChanged();
    });
}

void BudsLink::watchLog() {
    const QFileInfo info(m_logPath);
    if (info.dir().exists() && !m_logWatcher->directories().contains(info.absolutePath()))
        m_logWatcher->addPath(info.absolutePath());
    if (info.exists() && !m_logWatcher->files().contains(m_logPath))
        m_logWatcher->addPath(m_logPath);
    if (m_logPos < 0)
        m_logPos = info.exists() ? info.size() : 0;
}

void BudsLink::readLog() {
    QFile file(m_logPath);
    if (!file.open(QIODevice::ReadOnly))
        return;
    if (file.size() < m_logPos) { // rotated: a fresh file
        m_logPos = 0;
        m_logPartial.clear();
    }
    if (!file.seek(m_logPos))
        return;
    const auto chunk = file.readAll();
    m_logPos += chunk.size();
    parseLog(chunk);
}

void BudsLink::parseLog(const QByteArray& chunk) {
    m_logPartial += chunk;
    const auto end = m_logPartial.lastIndexOf('\n');
    if (end < 0)
        return;
    const auto text = QString::fromUtf8(m_logPartial.left(end));
    m_logPartial.remove(0, end + 1);

    // Logged by BudsLink's Redmi/Xiaomi device on every wear change
    static const QRegularExpression k_re(u"Inear status left: (true|false) Right: (true|false)"_s);
    auto it = k_re.globalMatch(text);
    bool found = false;
    bool left = false;
    bool right = false;
    while (it.hasNext()) {
        const auto m = it.next();
        left = m.captured(1) == u"true"_s;
        right = m.captured(2) == u"true"_s;
        found = true;
    }
    if (!found || (m_inEarKnown && left == m_leftInEar && right == m_rightInEar))
        return;
    m_inEarKnown = true;
    m_leftInEar = left;
    m_rightInEar = right;
    emit inEarChanged();
}

void BudsLink::onDeviceAdded(const QDBusObjectPath& path) {
    setAvailable(true);
    loadDevice(path.path());
}

void BudsLink::onDeviceRemoved(const QDBusObjectPath& path) {
    if (m_devices.remove(path.path()) == 0)
        return;
    m_order.removeAll(path.path());
    emit devicesChanged();
    if (m_order.isEmpty() && m_inEarKnown) {
        m_inEarKnown = false;
        emit inEarChanged();
    }
}

void BudsLink::onPropertiesChanged(const QDBusMessage& msg) {
    const auto args = msg.arguments();
    if (args.size() < 2 || args.at(0).toString() != k_deviceIface)
        return;
    const auto it = m_devices.find(msg.path());
    if (it == m_devices.end())
        return;

    const auto changed = qdbus_cast<QVariantMap>(args.at(1).value<QDBusArgument>());
    if (changed.contains(u"Alias"_s))
        it->alias = changed.value(u"Alias"_s).toString();
    if (changed.contains(u"Config"_s))
        it->config = parseJson(changed.value(u"Config"_s));
    if (changed.contains(u"State"_s))
        it->state = parseJson(changed.value(u"State"_s));
    emit devicesChanged();
}

} // namespace caelestia::shell::services
