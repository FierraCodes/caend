#pragma once

#include <qfilesystemwatcher.h>
#include <qfuturewatcher.h>
#include <qqmlintegration.h>
#include <qtimer.h>
#include <qvariant.h>

#include "service.hpp"

namespace caelestia::shell::services {

// Battery of HID peripherals the kernel doesn't report to UPower (ATK F1 mouse, Logitech G735 headset).
// Read over hidraw once when referenced, and again when a device is plugged or unplugged.
class HidBattery : public Service {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

    // [{ kind: "mouse" | "headset", percent: int, charging: bool, wired: bool }]
    Q_PROPERTY(QVariantList devices READ devices NOTIFY devicesChanged)

public:
    explicit HidBattery(QObject* parent = nullptr);

    [[nodiscard]] QVariantList devices() const;

signals:
    void devicesChanged();

private:
    void start() override;
    void stop() override;
    void refresh();

    QFileSystemWatcher* m_watcher;
    QTimer* m_debounce;
    QFutureWatcher<QVariantList>* m_future;
    QVariantList m_devices;
    bool m_running = false;
    bool m_pending = false;
};

} // namespace caelestia::shell::services
