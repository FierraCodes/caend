#include "hidbattery.hpp"

#include <qdeadlinetimer.h>
#include <qdir.h>
#include <qfile.h>
#include <qfileinfo.h>
#include <qtconcurrentrun.h>

#include <fcntl.h>
#include <poll.h>
#include <unistd.h>

#include <algorithm>
#include <array>
#include <optional>

namespace caelestia::shell::services {

using Qt::StringLiterals::operator""_s;

namespace {

struct Node {
    QString dev;
    quint16 vid;
    quint16 pid;
    int iface;
};

struct Reading {
    int percent;
    bool charging;
};

QByteArray readSys(const QString& path) {
    QFile f(path);
    return f.open(QIODevice::ReadOnly) ? f.readAll().trimmed() : QByteArray();
}

// Every hidraw node with its USB ids and interface number, from sysfs (no need to open the nodes)
QList<Node> listNodes() {
    QList<Node> nodes;
    const QDir dir(u"/sys/class/hidraw"_s);
    for (const auto& name : dir.entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        const QString sys = dir.filePath(name) + u"/device"_s;
        for (const auto& line : readSys(sys + u"/uevent"_s).split('\n')) {
            // HID_ID=<bus>:<vid>:<pid>, all hex
            if (!line.startsWith("HID_ID=")) {
                continue;
            }
            const auto ids = line.mid(7).split(':');
            if (ids.size() != 3) {
                break;
            }
            // The interface number lives on the USB interface, the HID device's parent
            const QString usbIface = QFileInfo(QFileInfo(sys).canonicalFilePath()).path();
            nodes.append({ u"/dev/"_s + name, static_cast<quint16>(ids[1].toUInt(nullptr, 16)),
                static_cast<quint16>(ids[2].toUInt(nullptr, 16)),
                readSys(usbIface + u"/bInterfaceNumber"_s).toInt(nullptr, 16) });
            break;
        }
    }
    return nodes;
}

// Writes req, then reads reports until match accepts one or timeoutMs passes
template <typename Match>
std::optional<Reading> exchange(const QString& dev, const QByteArray& req, int timeoutMs, Match match) {
    const int fd = ::open(QFile::encodeName(dev).constData(), O_RDWR | O_NONBLOCK | O_CLOEXEC);
    if (fd < 0) {
        return std::nullopt;
    }
    std::optional<Reading> out;
    if (::write(fd, req.constData(), static_cast<size_t>(req.size())) == req.size()) {
        const QDeadlineTimer deadline(timeoutMs);
        std::array<uchar, 64> buf{};
        pollfd pfd{ fd, POLLIN, 0 };
        while (!out && !deadline.hasExpired()) {
            if (::poll(&pfd, 1, static_cast<int>(deadline.remainingTime())) <= 0) {
                break;
            }
            const auto n = ::read(fd, buf.data(), buf.size());
            if (n < 0) {
                break;
            }
            out = match(buf, static_cast<size_t>(n));
        }
    }
    ::close(fd);
    return out;
}

/* ATK F1 Ultimate 2.0 (Compx): 17-byte report 0x08, all bytes sum to 0x55 */
constexpr quint16 k_atkVid = 0x373b;
constexpr quint16 k_atkDonglePid = 0x11d9;

std::optional<QVariantMap> readMouse(QList<Node> nodes) {
    nodes.removeIf([](const Node& n) {
        return n.vid != k_atkVid;
    });
    // Wired first (the cable is the link actually talking to the mouse), then the vendor interface 1
    std::ranges::stable_sort(nodes, {}, [](const Node& n) {
        return std::pair(n.pid == k_atkDonglePid, n.iface != 1);
    });

    QByteArray req(17, '\0');
    req[0] = 0x08;
    req[1] = 0x04; // battery
    req[16] = static_cast<char>(0x55 - 0x08 - 0x04);

    for (const auto& n : nodes) {
        const auto r = exchange(n.dev, req, 300, [](const auto& b, size_t len) -> std::optional<Reading> {
            uchar sum = 0;
            for (size_t i = 0; i < 17; ++i) {
                sum = static_cast<uchar>(sum + b[i]);
            }
            if (len == 17 && b[0] == 0x08 && b[1] == 0x04 && sum == 0x55) {
                return Reading{ b[6], b[7] != 0 };
            }
            return std::nullopt;
        });
        if (r) {
            return QVariantMap{ { u"kind"_s, u"mouse"_s }, { u"percent"_s, r->percent }, { u"charging"_s, r->charging },
                { u"wired"_s, n.pid != k_atkDonglePid } };
        }
    }
    return std::nullopt;
}

/* Logitech G735 over its LIGHTSPEED dongle: HID++ 2.0 wrapped in 47-byte report 0xF2 */
constexpr quint16 k_g735Vid = 0x046d;
constexpr quint16 k_g735Pid = 0x0ad8;

std::optional<QVariantMap> readHeadset(const QList<Node>& nodes) {
    const auto it = std::ranges::find_if(nodes, [](const Node& n) {
        return n.vid == k_g735Vid && n.pid == k_g735Pid;
    });
    if (it == nodes.end()) {
        return std::nullopt;
    }

    // Frame header copied from G HUB's requests; then device 0, battery feature 0x02, function 0
    static constexpr std::array<uchar, 15> k_hdr = { 0xf2, 0x01, 0x05, 0x1e, 0xfa, 0x82, 0x40, 0xce, 0x00, 0x00, 0x00,
        0x20, 0x00, 0x00, 0x00 };
    QByteArray req(47, '\0');
    std::ranges::copy(k_hdr, req.begin());
    req[16] = 0x02;
    req[17] = 0x0c;

    const auto r = exchange(it->dev, req, 800, [](const auto& b, size_t len) -> std::optional<Reading> {
        if (len >= 21 && b[0] == 0xf2 && b[16] == 0x02 && b[17] == 0x0c) {
            return Reading{ b[18], b[20] != 0 };
        }
        return std::nullopt;
    });
    // 0% means the dongle answered but the headset is off
    if (!r || r->percent == 0) {
        return std::nullopt;
    }
    return QVariantMap{ { u"kind"_s, u"headset"_s }, { u"percent"_s, r->percent }, { u"charging"_s, r->charging },
        { u"wired"_s, false } };
}

QVariantList readAll() {
    const auto nodes = listNodes();
    QVariantList out;
    if (const auto m = readMouse(nodes)) {
        out << *m;
    }
    if (const auto h = readHeadset(nodes)) {
        out << *h;
    }
    return out;
}

} // namespace

HidBattery::HidBattery(QObject* parent)
    : Service(parent)
    , m_watcher(new QFileSystemWatcher(this))
    , m_debounce(new QTimer(this))
    , m_future(new QFutureWatcher<QVariantList>(this)) {
    // udev sets the node's permissions a moment after it appears
    m_debounce->setSingleShot(true);
    m_debounce->setInterval(1000);
    QObject::connect(m_debounce, &QTimer::timeout, this, &HidBattery::refresh);
    QObject::connect(m_watcher, &QFileSystemWatcher::directoryChanged, m_debounce, qOverload<>(&QTimer::start));

    QObject::connect(m_future, &QFutureWatcher<QVariantList>::finished, this, [this] {
        const auto devices = m_future->result();
        if (devices != m_devices) {
            m_devices = devices;
            emit devicesChanged();
        }
        if (m_pending) {
            m_pending = false;
            refresh();
        }
    });
}

QVariantList HidBattery::devices() const {
    return m_devices;
}

void HidBattery::start() {
    m_running = true;
    m_watcher->addPath(u"/dev"_s);
    refresh();
}

void HidBattery::stop() {
    m_running = false;
    m_debounce->stop();
    m_watcher->removePath(u"/dev"_s);
}

void HidBattery::refresh() {
    if (!m_running) {
        return;
    }
    if (m_future->isRunning()) {
        m_pending = true;
        return;
    }
    m_future->setFuture(QtConcurrent::run(readAll));
}

} // namespace caelestia::shell::services
