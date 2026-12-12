#pragma once

#include <qobject.h>
#include <qqmlintegration.h>
#include <qvariant.h>

namespace caelestia::shell {

// Parses RSS 2.0, RSS 1.0 (RDF) and Atom feeds
class FeedParser : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

public:
    // Returns { title, items: [{ title, link, date (ms since epoch, 0 if unknown), summary, image }] }.
    // Summaries are plain text, at most 400 characters. Malformed XML yields the items read so far.
    Q_INVOKABLE static QVariantMap parse(const QString& xml);
};

} // namespace caelestia::shell
