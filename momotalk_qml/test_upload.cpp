#include <QCoreApplication>
#include <QEventLoop>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QHttpMultiPart>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <cstdio>

int main(int argc, char *argv[]) {
    QCoreApplication app(argc, argv);
    QNetworkAccessManager mgr;
    QString serverUrl = "http://127.0.0.1:3000";

    // 1. 登录
    printf("🔑 登录...\n");
    QNetworkRequest loginReq(QUrl(serverUrl + "/api/auth/login"));
    loginReq.setHeader(QNetworkRequest::ContentTypeHeader, "application/json");
    QNetworkReply *loginReply = mgr.post(loginReq, "{\"name\":\"uploader\",\"password\":\"123\"}");
    QEventLoop el1;
    QObject::connect(loginReply, &QNetworkReply::finished, &el1, &QEventLoop::quit);
    el1.exec();

    QString token;
    if (loginReply->error() == QNetworkReply::NoError) {
        QJsonDocument doc = QJsonDocument::fromJson(loginReply->readAll());
        token = doc.object().value("token").toString();
        printf("✅ 登录成功\n");
    } else {
        printf("❌ 登录失败\n");
        return 1;
    }
    loginReply->deleteLater();

    // 2. multipart 上传
    printf("📤 测试 multipart 上传...\n");
    QFile file("/tmp/test_upload.txt");
    if (!file.open(QIODevice::ReadOnly)) { printf("❌ 无法读取测试文件\n"); return 1; }

    QNetworkRequest uploadReq(QUrl(serverUrl + "/api/upload"));
    uploadReq.setRawHeader("Authorization", ("Bearer " + token).toUtf8());
    QHttpMultiPart *mp = new QHttpMultiPart(QHttpMultiPart::FormDataType);
    QHttpPart part;
    part.setHeader(QNetworkRequest::ContentDispositionHeader,
        QVariant("form-data; name=\"file\"; filename=\"test.txt\""));
    part.setBodyDevice(&file);
    mp->append(part);

    QNetworkReply *reply = mgr.post(uploadReq, mp);
    mp->setParent(reply);
    QEventLoop el2;
    QObject::connect(reply, &QNetworkReply::finished, &el2, &QEventLoop::quit);
    el2.exec();

    QString url1;
    if (reply->error() == QNetworkReply::NoError) {
        QJsonDocument doc = QJsonDocument::fromJson(reply->readAll());
        url1 = doc.object().value("url").toString();
        printf("✅ multipart 上传: %s\n", url1.toUtf8().constData());
    } else {
        printf("❌ multipart 失败: %s\n", reply->errorString().toUtf8().constData());
    }
    reply->deleteLater();

    // 3. JSON path 上传
    printf("📤 测试 JSON path 上传...\n");
    QNetworkRequest jsonReq(QUrl(serverUrl + "/api/upload"));
    jsonReq.setHeader(QNetworkRequest::ContentTypeHeader, "application/json");
    jsonReq.setRawHeader("Authorization", ("Bearer " + token).toUtf8());
    QNetworkReply *reply2 = mgr.post(jsonReq, "{\"path\":\"/tmp/test_upload.txt\",\"name\":\"test.txt\"}");
    QEventLoop el3;
    QObject::connect(reply2, &QNetworkReply::finished, &el3, &QEventLoop::quit);
    el3.exec();

    QString url2;
    if (reply2->error() == QNetworkReply::NoError) {
        QJsonDocument doc = QJsonDocument::fromJson(reply2->readAll());
        url2 = doc.object().value("url").toString();
        printf("✅ JSON path 上传: %s\n", url2.toUtf8().constData());
    } else {
        printf("❌ JSON path 失败: %s\n", reply2->errorString().toUtf8().constData());
    }
    reply2->deleteLater();

    // 4. 验证文件
    if (!url1.isEmpty()) {
        printf("🔍 验证文件...\n");
        QNetworkReply *v = mgr.get(QNetworkRequest(QUrl(serverUrl + url1)));
        QEventLoop el4;
        QObject::connect(v, &QNetworkReply::finished, &el4, &QEventLoop::quit);
        el4.exec();
        if (v->error() == QNetworkReply::NoError)
            printf("✅ 内容: %s\n", v->readAll().trimmed().constData());
        else
            printf("❌ 访问失败\n");
        v->deleteLater();
    }

    printf("\n🎉 C++ 上传模块测试完成\n");
    return 0;
}
