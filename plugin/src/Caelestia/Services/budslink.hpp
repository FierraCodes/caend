#pragma once

#include <qdbusextratypes.h>
#include <qdbusmessage.h>
#include <qhash.h>
#include <qobject.h>
#include <qqmlintegration.h>
#include <qstring.h>
#include <qvariant.h>

class QDBusServiceWatcher;
class QFileSystemWatcher;
class QTimer;

namespace caelestia::shell::services {

// Earbud controls (ANC mode, batteries, options) from the BudsLink Flatpak's session D-Bus API.
// Everything is signal driven; the only timer is the keep-alive BudsLink's HoldService protocol requires.
class BudsLink : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

    // Ask BudsLink to run (D-Bus activates it) while true, e.g. while a Bluetooth device is connected
    Q_PROPERTY(bool active READ active WRITE setActive NOTIFY activeChanged)
    // BudsLink currently owns its bus name
    Q_PROPERTY(bool available READ available NOTIFY availableChanged)
    // [{ path, alias, config, state }], config/state are BudsLink's DataHandler objects
    Q_PROPERTY(QVariantList devices READ devices NOTIFY devicesChanged)
    // Ear detection, read from BudsLink's runtime log (it isn't on D-Bus). Needs BudsLink's logging enabled.
    Q_PROPERTY(bool inEarKnown READ inEarKnown NOTIFY inEarChanged)
    Q_PROPERTY(bool leftInEar READ leftInEar NOTIFY inEarChanged)
    Q_PROPERTY(bool rightInEar READ rightInEar NOTIFY inEarChanged)

public:
    explicit BudsLink(QObject* parent = nullptr);
    ~BudsLink() override;

    [[nodiscard]] bool active() const { return m_active; }

    void setActive(bool active);

    [[nodiscard]] bool available() const { return m_available; }

    [[nodiscard]] QVariantList devices() const;

    [[nodiscard]] bool inEarKnown() const { return m_inEarKnown; }

    [[nodiscard]] bool leftInEar() const { return m_leftInEar; }

    [[nodiscard]] bool rightInEar() const { return m_rightInEar; }

    // Applies BudsLink log text; public for the self-test
    void parseLog(const QByteArray& chunk);

    // Sends a widget action, e.g. ("toggle1State", 3) selects the third noise control button
    Q_INVOKABLE void uiAction(const QString& path, const QString& action, int value);

signals:
    void activeChanged();
    void availableChanged();
    void devicesChanged();
    void inEarChanged();

private slots:
    void onDeviceAdded(const QDBusObjectPath& path);
    void onDeviceRemoved(const QDBusObjectPath& path);
    void onPropertiesChanged(const QDBusMessage& msg);

private:
    struct Device {
        QString alias;
        QVariantMap config;
        QVariantMap state;
    };

    void hold();
    void release();
    void reload();
    void clear();
    void loadDevice(const QString& path);
    void setAvailable(bool available);
    void watchLog();
    void readLog();

    bool m_active = false;
    bool m_available = false;
    QStringList m_order; // device paths in the order BudsLink reported them
    QHash<QString, Device> m_devices;
    QDBusServiceWatcher* m_watcher = nullptr;
    QTimer* m_heartbeat = nullptr;

    bool m_inEarKnown = false;
    bool m_leftInEar = false;
    bool m_rightInEar = false;
    QString m_logPath;
    qint64 m_logPos = -1;    // -1: skip what is already in the file
    QByteArray m_logPartial; // trailing line not yet terminated
    QFileSystemWatcher* m_logWatcher = nullptr;
};

} // namespace caelestia::shell::services
