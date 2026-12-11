#include "feedparser.hpp"

#include <qdatetime.h>
#include <qhash.h>
#include <qregularexpression.h>
#include <qtextdocumentfragment.h>
#include <qxmlstream.h>

#include <optional>

using Qt::StringLiterals::operator""_s;

namespace caelestia::shell {

namespace {

constexpr qsizetype k_summaryLimit = 400;

// RFC 822 dates as feeds write them. Qt only takes numeric zones and checks the weekday (which
// some feeds get wrong), so drop the weekday and map named zones to offsets first.
QDateTime parseRfc822(QString text) {
    static const QRegularExpression k_weekday(uR"(^[A-Za-z]{3},\s*)"_s);
    static const QRegularExpression k_zone(uR"(\s([A-Za-z]{1,3})$)"_s);
    static const QHash<QString, QString> k_zones{
        { u"GMT"_s, u"+0000"_s },
        { u"UT"_s, u"+0000"_s },
        { u"UTC"_s, u"+0000"_s },
        { u"Z"_s, u"+0000"_s },
        { u"EST"_s, u"-0500"_s },
        { u"EDT"_s, u"-0400"_s },
        { u"CST"_s, u"-0600"_s },
        { u"CDT"_s, u"-0500"_s },
        { u"MST"_s, u"-0700"_s },
        { u"MDT"_s, u"-0600"_s },
        { u"PST"_s, u"-0800"_s },
        { u"PDT"_s, u"-0700"_s },
    };

    text.remove(k_weekday);
    const auto match = k_zone.match(text);
    if (match.hasMatch())
        text.replace(
            match.capturedStart(1), match.capturedLength(1), k_zones.value(match.captured(1).toUpper(), u"+0000"_s));
    return QDateTime::fromString(text, Qt::RFC2822Date);
}

qint64 parseDate(const QString& raw) {
    const QString text = raw.trimmed();
    if (text.isEmpty())
        return 0;

    auto date = QDateTime::fromString(text, Qt::ISODateWithMs);
    if (!date.isValid())
        date = parseRfc822(text);
    return date.isValid() ? date.toMSecsSinceEpoch() : 0;
}

QString toPlain(const QString& html) {
    // Images become U+FFFC object replacement characters in plain text
    QString text =
        QTextDocumentFragment::fromHtml(html).toPlainText().remove(QChar::ObjectReplacementCharacter).simplified();
    if (text.size() > k_summaryLimit)
        text = text.left(k_summaryLimit - 1).trimmed() + u"…"_s;
    return text;
}

// First <img src> in an HTML summary, for feeds that only embed their picture
QString firstImage(const QString& html) {
    static const QRegularExpression k_img(
        uR"(<img[^>]+src\s*=\s*["']([^"']+)["'])"_s, QRegularExpression::CaseInsensitiveOption);
    const auto match = k_img.match(html);
    // The attribute is still HTML-escaped (e.g. &#038; for &)
    return match.hasMatch() ? QTextDocumentFragment::fromHtml(match.captured(1)).toPlainText().trimmed() : QString();
}

bool isImage(const QXmlStreamAttributes& attrs) {
    const auto type = attrs.value(u"type"_s);
    const auto medium = attrs.value(u"medium"_s);
    return medium == u"image"_s || type.startsWith(u"image/"_s) || (type.isEmpty() && medium.isEmpty());
}

struct Item {
    QString title;
    QString link;
    QString date;
    QString summary;
    QString content;
    QString image;

    // Reads the item child element the reader is on
    void readElement(QXmlStreamReader& reader) {
        const auto name = reader.name();
        const auto attrs = reader.attributes();

        if (name == u"title"_s) {
            title = reader.readElementText(QXmlStreamReader::IncludeChildElements);
        } else if (name == u"link"_s) {
            readLink(reader, attrs);
        } else if (name == u"pubDate"_s || name == u"published"_s || name == u"date"_s ||
                   (name == u"updated"_s && date.isEmpty())) {
            date = reader.readElementText();
        } else if (name == u"description"_s || name == u"summary"_s) {
            summary = reader.readElementText(QXmlStreamReader::IncludeChildElements);
        } else if (name == u"encoded"_s || (name == u"content"_s && !attrs.hasAttribute(u"url"_s))) {
            content = reader.readElementText(QXmlStreamReader::IncludeChildElements);
        } else if ((name == u"thumbnail"_s || name == u"content"_s || name == u"enclosure"_s) &&
                   attrs.hasAttribute(u"url"_s) && image.isEmpty() && isImage(attrs)) {
            image = attrs.value(u"url"_s).toString();
        }
    }

    // Atom: <link rel="alternate" href="..."/>; RSS: <link>url</link>
    void readLink(QXmlStreamReader& reader, const QXmlStreamAttributes& attrs) {
        if (!attrs.hasAttribute(u"href"_s)) {
            if (link.isEmpty())
                link = reader.readElementText().trimmed();
            return;
        }

        const auto rel = attrs.value(u"rel"_s);
        if ((rel.isEmpty() || rel == u"alternate"_s) && link.isEmpty())
            link = attrs.value(u"href"_s).toString();
        else if (rel == u"enclosure"_s && image.isEmpty() && attrs.value(u"type"_s).startsWith(u"image/"_s))
            image = attrs.value(u"href"_s).toString();
    }

    [[nodiscard]] QVariantMap toMap() const {
        const QString body = summary.isEmpty() ? content : summary;
        QString img = image;
        if (img.isEmpty())
            img = firstImage(body);
        if (img.isEmpty())
            img = firstImage(content);

        return {
            { u"title"_s, toPlain(title) },
            { u"link"_s, link },
            { u"date"_s, parseDate(date) },
            { u"summary"_s, toPlain(body) },
            { u"image"_s, img },
        };
    }
};

bool isItem(QStringView name) {
    return name == u"item"_s || name == u"entry"_s;
}

} // namespace

QVariantMap FeedParser::parse(const QString& xml) {
    QXmlStreamReader reader(xml);
    QString feedTitle;
    QVariantList items;
    std::optional<Item> item;

    while (!reader.atEnd()) {
        reader.readNext();

        if (reader.isStartElement()) {
            if (isItem(reader.name()))
                item.emplace();
            else if (item)
                item->readElement(reader);
            else if (reader.name() == u"title"_s && feedTitle.isEmpty())
                feedTitle = reader.readElementText(QXmlStreamReader::IncludeChildElements).simplified();
        } else if (reader.isEndElement() && item && isItem(reader.name())) {
            items.append(item->toMap());
            item.reset();
        }
    }

    return { { u"title"_s, feedTitle }, { u"items"_s, items } };
}

} // namespace caelestia::shell
