#!/bin/bash

# 1. 确保遇到错误就停止
set -e

# 2. 这里的路径必须确认是对的！
# (根据你之前的上下文，你的是 26.1.10909125 和 6.7.3)
export ANDROID_SDK_ROOT=$HOME/android-sdk
export ANDROID_NDK_ROOT=$HOME/android-sdk/ndk/26.1.10909125
export QT_PATH=$HOME/Qt/6.7.3
export JAVA_HOME=/usr/lib/jvm/temurin-17-jdk # 或者你的 JDK 路径

# 3. 创建构建目录
if [ -d "build-android" ]; then
    rm -rf build-android
fi
mkdir build-android
cd build-android

# 4. 运行 CMake (李逵版)
echo "🚀 Configuring with Android Qt..."
$QT_PATH/android_arm64_v8a/bin/qt-cmake .. \
  -DANDROID_SDK_ROOT=$ANDROID_SDK_ROOT \
  -DANDROID_NDK_ROOT=$ANDROID_NDK_ROOT \
  -DQT_ANDROID_ABIS="arm64-v8a" \
  -DQT_HOST_PATH=$QT_PATH/gcc_64 \
  -DQT_ANDROID_PACKAGE_SOURCE_DIR=../android

# 5. 编译
echo "🔨 Building libraries..."
make -j$(nproc)

# 6. 打包 APK
echo "📦 Packaging APK..."
make apk

echo "✅ Done! APK is at:"
echo "build-android/android-build/build/outputs/apk/debug/appMoMoTalk-debug.apk"
