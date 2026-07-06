#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QIcon>
#include <QDebug>
#include "fileuploader.h"

int main(int argc, char *argv[])
{
    QGuiApplication::setHighDpiScaleFactorRoundingPolicy(Qt::HighDpiScaleFactorRoundingPolicy::PassThrough);
    QGuiApplication app(argc, argv);

    app.setOrganizationName("MoMoTalk");
    app.setApplicationName("MoMoTalk");

    // 注册 C++ 文件上传器到 QML
    FileUploader uploader;
    FileDownloader downloader;
    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty("fileUploader", &uploader);
    engine.rootContext()->setContextProperty("fileDownloader", &downloader);

    const QUrl url(u"qrc:/MoMoTalk/Main.qml"_qs);

    QObject::connect(&engine, &QQmlApplicationEngine::objectCreated,
                     &app, [url](QObject *obj, const QUrl &objUrl) {
                         if (!obj && url == objUrl) {
                             qCritical() << "❌ [Fatal] 无法加载 QML 资源:" << url;
                             QCoreApplication::exit(-1);
                         } else {
                             qInfo() << "✅ [Success] MoMoTalk 终端已就绪";
                         }
                     }, Qt::QueuedConnection);

    engine.load(url);

    return app.exec();
}
