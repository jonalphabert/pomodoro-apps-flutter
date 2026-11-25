# FocusFlow Android/Flutter development image (Phase 1 feasibility baseline).
# Pinned toolchain; non-root user; no secrets; no emulator (see docs/TECHNICAL_FEASIBILITY.md).
#
# Accepting the Android SDK licenses is an explicit developer action:
#   docker compose build --build-arg ACCEPT_ANDROID_SDK_LICENSES=yes dev
# (scripts/bootstrap.sh passes it after printing the notice).

# Eclipse Temurin JDK 21.0.13+2 on Ubuntu 24.04 (noble), pinned by digest.
FROM eclipse-temurin:21-jdk-noble@sha256:dc333cdac241f073941f043792f2a2f9b790bfe7cd98ef2843c08880986708de

ARG ACCEPT_ANDROID_SDK_LICENSES=no
ARG FLUTTER_VERSION=3.50.1
ARG FLUTTER_SHA256=4ad17fc8462fbcef2ba19ff4a78c0a16b7147fde1add8578e267ea62cdb92678
ARG CMDLINE_TOOLS_BUILD=16111833
ARG CMDLINE_TOOLS_SHA1=e025545c62a8e64c7559119566a569fb1dec5f60
# Android SDK packages actually required by the Flutter 3.50.1 template build
# (observed as auto-installed by AGP during a clean `flutter build apk --debug`;
# see docs/TECHNICAL_FEASIBILITY.md §2). android-35 is requested by plugins.
ARG ANDROID_PACKAGES="platform-tools platforms;android-36 platforms;android-35 build-tools;36.0.0 ndk;28.2.13676358 cmake;3.22.1"
ARG USER_UID=1000
ARG USER_GID=1000

ENV DEBIAN_FRONTEND=noninteractive \
    ANDROID_HOME=/opt/android-sdk \
    ANDROID_SDK_ROOT=/opt/android-sdk \
    FLUTTER_HOME=/opt/flutter \
    PUB_CACHE=/home/dev/.pub-cache \
    GRADLE_USER_HOME=/home/dev/.gradle \
    FLUTTER_SUPPRESS_ANALYTICS=true \
    CI=true
ENV PATH=${FLUTTER_HOME}/bin:${ANDROID_HOME}/cmdline-tools/latest/bin:${ANDROID_HOME}/platform-tools:${PATH}

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      ca-certificates curl git unzip xz-utils zip file \
 && rm -rf /var/lib/apt/lists/*

# Non-root user (the base image ships an "ubuntu" user with uid 1000; replace it).
RUN (userdel -r ubuntu 2>/dev/null || true) \
 && groupadd -g ${USER_GID} dev \
 && useradd -m -u ${USER_UID} -g ${USER_GID} -s /bin/bash dev \
 && mkdir -p ${ANDROID_HOME} ${FLUTTER_HOME} /workspace \
 && chown -R dev:dev ${ANDROID_HOME} ${FLUTTER_HOME} /workspace

USER dev
WORKDIR /home/dev
# Pre-create mount points so named volumes inherit dev ownership.
RUN mkdir -p /home/dev/.pub-cache /home/dev/.gradle /home/dev/.android

# Flutter SDK (stable archive, checksum verified).
RUN curl -fsSL --retry 8 --retry-delay 5 --retry-all-errors -C - -o /tmp/flutter.tar.xz \
      "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${FLUTTER_VERSION}-stable.tar.xz" \
 && echo "${FLUTTER_SHA256}  /tmp/flutter.tar.xz" | sha256sum -c - \
 && tar -xJf /tmp/flutter.tar.xz -C /opt \
 && rm /tmp/flutter.tar.xz \
 && git config --global --add safe.directory ${FLUTTER_HOME} \
 && flutter config --no-analytics --no-cli-animations \
      --no-enable-web --no-enable-linux-desktop --no-enable-macos-desktop --no-enable-windows-desktop \
 && dart --disable-analytics

# Android command-line tools (Google publishes SHA-1 only).
RUN curl -fsSL --retry 8 --retry-delay 5 --retry-all-errors -C - -o /tmp/cmdline.zip \
      "https://dl.google.com/android/repository/commandlinetools-linux-${CMDLINE_TOOLS_BUILD}_latest.zip" \
 && echo "${CMDLINE_TOOLS_SHA1}  /tmp/cmdline.zip" | sha1sum -c - \
 && mkdir -p ${ANDROID_HOME}/cmdline-tools \
 && unzip -q /tmp/cmdline.zip -d /tmp/cmdline \
 && mv /tmp/cmdline/cmdline-tools ${ANDROID_HOME}/cmdline-tools/latest \
 && rm -rf /tmp/cmdline /tmp/cmdline.zip

RUN if [ "${ACCEPT_ANDROID_SDK_LICENSES}" != "yes" ]; then \
      echo "Refusing to install Android SDK packages: pass --build-arg ACCEPT_ANDROID_SDK_LICENSES=yes after reviewing the licenses (sdkmanager --licenses)." >&2; \
      exit 1; \
    fi \
 && yes | sdkmanager --licenses > /dev/null \
 && sdkmanager --install ${ANDROID_PACKAGES} > /dev/null \
 && flutter precache --android --no-ios --no-web --no-linux --no-windows --no-macos --no-fuchsia

# Separate layer so its exit code can't mask the install step above. Fails
# the build if the Android toolchain is not green. Output goes to a file first
# (piping into `grep -q` closes the pipe early and crashes flutter's writer).
RUN flutter doctor -v > /tmp/doctor.txt 2>&1; cat /tmp/doctor.txt; \
    grep -q "\[✓\] Android toolchain" /tmp/doctor.txt && rm /tmp/doctor.txt

WORKDIR /workspace
CMD ["bash"]
