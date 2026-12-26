#include "visualanalyser.hpp"

#include <qmetaobject.h>
#include <qqmlengine.h>
#include <qquickitemgrabresult.h>
#include <qquickwindow.h>
#include <qquickimageprovider.h>
#include <qsize.h>
#include <qtconcurrentrun.h>

#include "remotecache.hpp"

namespace caelestia::shell::multimedia {

namespace {

constexpr QSize k_providerSize(64, 64);

} // namespace

VisualAnalyser::VisualAnalyser(QObject* parent)
    : QObject(parent) {
    QObject::connect(RemoteCache::instance(), &RemoteCache::updated, this, [this](const QUrl& url, const QUrl& file) {
        if (QUrl(m_source) == url)
            analyse(file.toLocalFile());
    });
}

QString VisualAnalyser::source() const {
    return m_source;
}

void VisualAnalyser::setSource(const QString& source) {
    if (m_source == source)
        return;

    m_source = source;
    emit sourceChanged();

    if (m_complete)
        resolve();
}

QQuickItem* VisualAnalyser::sourceItem() const {
    return m_sourceItem;
}

void VisualAnalyser::setSourceItem(QQuickItem* sourceItem) {
    if (m_sourceItem == sourceItem)
        return;

    m_sourceItem = sourceItem;
    emit sourceItemChanged();

    if (m_complete)
        resolve();
}

void VisualAnalyser::classBegin() {}

void VisualAnalyser::componentComplete() {
    m_complete = true;
    resolve();
}

void VisualAnalyser::resolve() {
    const QUrl url(m_source);
    if (RemoteCache::isRemote(url)) {
        RemoteCache::instance()->fetch(url).then(this, [this, url](const QUrl& file) {
            if (QUrl(m_source) == url)
                analyse(file.toLocalFile());
        });
    } else if (url.scheme() == u"image") {
        analyseProvider(url);
    } else {
        analyse(url.isLocalFile() ? url.toLocalFile() : m_source);
    }
}

void VisualAnalyser::analyse(const QString& path) {
    apply(media::analyseForPath(path));
}

void VisualAnalyser::analyseProvider(const QUrl& url) {
    const auto* engine = qmlEngine(this);
    if (!engine)
        return;

    auto* const base = engine->imageProvider(url.host());
    if (!base)
        return;

    // Keep the ?path= / ?fallback= query, drop only scheme, host and leading slash
    const auto id = url.toString(QUrl::RemoveScheme | QUrl::RemoveAuthority).mid(1);

    if (base->imageType() == QQmlImageProviderBase::Image) {
        auto* const provider = static_cast<QQuickImageProvider*>(base);
        apply(QtConcurrent::run([provider, id] {
            QSize size;
            return media::analyseImage(provider->requestImage(id, &size, k_providerSize));
        }));
    } else if (m_sourceItem) {
        // Never call a Pixmap provider from here. Quickshell's icon provider runs QIcon::pixmap, which
        // is not thread-safe, and Qt calls the same provider from its image reader thread for every
        // asynchronous Image. Doing it on the main thread too crashed the shell at startup
        // (pure virtual call / SIGSEGV in QPlatformPixmap::fromFile). Read the rendered item instead.
        QMetaObject::invokeMethod(this, &VisualAnalyser::grabSourceItem, Qt::QueuedConnection);
    }
}

void VisualAnalyser::grabSourceItem() {
    auto* const item = m_sourceItem.data();
    if (!item || QUrl(m_source).scheme() != u"image")
        return;

    // Wait for the image to load (QQuickImageBase: status 1 == Ready), for a window and for a size
    const auto* const meta = item->metaObject();
    if (const int idx = meta->indexOfProperty("status"); idx >= 0) {
        const auto prop = meta->property(idx);
        if (prop.read(item).toInt() != 1) {
            QObject::connect(item, prop.notifySignal(), this,
                metaObject()->method(metaObject()->indexOfSlot("grabSourceItem()")), Qt::SingleShotConnection);
            return;
        }
    }
    if (!item->window()) {
        QObject::connect(
            item, &QQuickItem::windowChanged, this, &VisualAnalyser::grabSourceItem, Qt::SingleShotConnection);
        return;
    }
    if (!item->window()->isVisible()) {
        QObject::connect(item->window(), &QQuickWindow::visibleChanged, this, &VisualAnalyser::grabSourceItem,
            Qt::SingleShotConnection);
        return;
    }
    if (item->width() <= 0 || item->height() <= 0) {
        QObject::connect(
            item, &QQuickItem::widthChanged, this, &VisualAnalyser::grabSourceItem, Qt::SingleShotConnection);
        QObject::connect(
            item, &QQuickItem::heightChanged, this, &VisualAnalyser::grabSourceItem, Qt::SingleShotConnection);
        return;
    }

    const auto result = item->grabToImage(k_providerSize);
    if (!result)
        return;

    QObject::connect(result.data(), &QQuickItemGrabResult::ready, this, [this, result] {
        apply(QtConcurrent::run([image = result->image()] {
            return media::analyseImage(image);
        }));
    });
}

void VisualAnalyser::apply(QFuture<media::Analysis> future) {
    future.then(this, [this, source = m_source](media::Analysis analysis) {
        if (source != m_source)
            return;

        m_analysis = std::move(analysis);
        emit dominantColourChanged();
        emit luminanceChanged();
    });
}

QColor VisualAnalyser::dominantColour() const {
    return m_analysis.dominant;
}

qreal VisualAnalyser::luminance() const {
    return m_analysis.luminance;
}

} // namespace caelestia::shell::multimedia
