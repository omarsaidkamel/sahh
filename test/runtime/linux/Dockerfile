ARG UBUNTU_VERSION=22.04
FROM ubuntu:${UBUNTU_VERSION}
ENV DEBIAN_FRONTEND=noninteractive
# Test display/accessibility tools and a software graphics driver; no SDK or compiler.
RUN apt-get update && apt-get install -y --no-install-recommends \
    xvfb xauth dbus-x11 openbox x11-utils xdotool xclip python3 python3-pyatspi \
    python3-gi gir1.2-gtk-3.0 fonts-noto-core libgl1-mesa-dri \
    && rm -rf /var/lib/apt/lists/*
COPY packages/ /packages/
RUN apt-get update && apt-get install -y --no-install-recommends /packages/*.deb \
    && rm -rf /var/lib/apt/lists/* && useradd --create-home tester && mkdir -p /tmp/.X11-unix && chmod 1777 /tmp/.X11-unix
COPY probe.py external_entry.py /runtime/
USER tester
WORKDIR /home/tester
ENV DISPLAY=:99 XDG_SESSION_TYPE=x11 LIBGL_ALWAYS_SOFTWARE=1 NO_AT_BRIDGE=0
CMD ["dbus-run-session", "--", "python3", "/runtime/probe.py"]
