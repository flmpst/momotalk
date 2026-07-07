cmake_minimum_required(VERSION 3.16)

project(MoMoTalk VERSION 0.1 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# 查找 Qt6 组件 (核心、界面、网络、WebSocket)
find_package(Qt6 REQUIRED COMPONENTS Quick Network WebSockets)

qt_standard_project_setup()

# 添加可执行文件
qt_add_executable(appMoMoTalk
    main.cpp
    fileuploader.h
)
# 假设你的项目 target 名字叫 appMoMoTalk (注意前面有个 app 前缀是 Qt 自动加的，但这里写名字就行)
# 这一行告诉 CMake："我的 AndroidManifest.xml 在当前目录下的 android 文件夹里"

set_property(TARGET appMoMoTalk PROPERTY QT_ANDROID_PACKAGE_SOURCE_DIR ${CMAKE_CURRENT_SOURCE_DIR}/android)

# 嵌入 QML 文件到资源中 (防止路径问题)
qt_add_qml_module(appMoMoTalk
    URI MoMoTalk
    VERSION 1.0
    QML_FILES
        Main.qml
        Login.qml
        ContactList.qml
        ChatInterface.qml
        AppFunctions.qml
        CustomTitleBar.qml
        Register.qml
        ServerSelect.qml
        SideBar.qml
        MyProfile.qml
        CreateGroup.qml
        GroupManage.qml
        FrulinkHeader.qml
        ChannelSwitcher.qml
        PostCard.qml
        PostMedia.qml
        PostEditor.qml
        CommentSection.qml
        EmptyState.qml
        TimelinePage.qml
        UserProfilePage.qml
        AdminPanel.qml
        DeviceManage.qml
)

# 链接库
target_link_libraries(appMoMoTalk
    PRIVATE Qt6::Quick Qt6::Network Qt6::WebSockets
)
