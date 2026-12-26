#pragma once

#include <qcolor.h>
#include <qfuture.h>
#include <qobject.h>
#include <qpointer.h>
#include <qqmlintegration.h>
#include <qqmlparserstatus.h>
#include <qquickitem.h>
#include <qurl.h>

#include <caelestia/media/analysis.hpp>

namespace caelestia::shell::multimedia {

class VisualAnalyser : public QObject, public QQmlParserStatus {
    Q_OBJECT
    Q_INTERFACES(QQmlParserStatus)
    QML_ELEMENT

    Q_PROPERTY(QString source READ source WRITE setSource NOTIFY sourceChanged)
    // The item that renders `source`. Pixmap image providers (image://icon/...) are analysed by
    // grabbing this item: calling such a provider directly races Qt's own image reader thread.
    Q_PROPERTY(QQuickItem* sourceItem READ sourceItem WRITE setSourceItem NOTIFY sourceItemChanged)
    Q_PROPERTY(QColor dominantColour READ dominantColour NOTIFY dominantColourChanged)
    Q_PROPERTY(qreal luminance READ luminance NOTIFY luminanceChanged)

public:
    explicit VisualAnalyser(QObject* parent = nullptr);

    [[nodiscard]] QString source() const;
    void setSource(const QString& source);

    [[nodiscard]] QQuickItem* sourceItem() const;
    void setSourceItem(QQuickItem* sourceItem);

    [[nodiscard]] QColor dominantColour() const;
    [[nodiscard]] qreal luminance() const;

    void classBegin() override;
    void componentComplete() override;

signals:
    void sourceChanged();
    void sourceItemChanged();
    void dominantColourChanged();
    void luminanceChanged();

private slots:
    void grabSourceItem();

private:
    QString m_source;
    QPointer<QQuickItem> m_sourceItem;
    media::Analysis m_analysis;
    bool m_complete = false;

    void resolve();
    void analyse(const QString& path);
    void analyseProvider(const QUrl& url);
    void apply(QFuture<media::Analysis> future);
};

} // namespace caelestia::shell::multimedia
