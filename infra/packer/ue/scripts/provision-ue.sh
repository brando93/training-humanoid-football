#!/usr/bin/env bash
# Provisions the Unreal workstation AMI. Runs as root on the build instance (no GPU).
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
log() { echo "==> $*"; }

log "Desktop (XFCE + LightDM) and graphics tools"
apt-get update -y
apt-get install -y --no-install-recommends \
  xfce4 xfce4-terminal thunar lightdm lightdm-gtk-greeter xserver-xorg-core xserver-xorg-input-all \
  dbus-x11 x11-xserver-utils xdg-utils mesa-utils vulkan-tools libvulkan1 \
  unzip jq git git-lfs curl ca-certificates gnupg file
apt-get purge -y light-locker xfce4-screensaver xscreensaver 2>/dev/null || true
git lfs install --system

log "Firefox (Mozilla APT repo; Ubuntu's package is a snap)"
install -d -m 0755 /etc/apt/keyrings
curl -fsSL https://packages.mozilla.org/apt/repo-signing-key.gpg -o /etc/apt/keyrings/packages.mozilla.org.asc
echo "deb [signed-by=/etc/apt/keyrings/packages.mozilla.org.asc] https://packages.mozilla.org/apt mozilla main" \
  > /etc/apt/sources.list.d/mozilla.list
printf 'Package: *\nPin: origin packages.mozilla.org\nPin-Priority: 1000\n' > /etc/apt/preferences.d/mozilla
apt-get update -y && apt-get install -y firefox

log "AWS CLI"
if ! command -v aws >/dev/null 2>&1; then
  curl -sSfL -o /tmp/awscliv2.zip https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip
  unzip -q /tmp/awscliv2.zip -d /tmp && /tmp/aws/install && rm -rf /tmp/aws /tmp/awscliv2.zip
fi

log "Amazon DCV (free on EC2)"
cd /tmp
curl -fsSLO https://d1uj6qtbmh3dt5.cloudfront.net/NICE-GPG-KEY && gpg --import NICE-GPG-KEY
curl -fsSLO https://d1uj6qtbmh3dt5.cloudfront.net/nice-dcv-ubuntu2404-x86_64.tgz
tar -xzf nice-dcv-ubuntu2404-x86_64.tgz
cd nice-dcv-*-ubuntu2404-x86_64
apt-get install -y ./nice-dcv-server_*.deb ./nice-dcv-web-viewer_*.deb ./nice-xdcv_*.deb
usermod -aG video dcv
cd /tmp && rm -rf nice-dcv-*

log "Auto-login of ubuntu into XFCE (DCV console session needs a logged-in desktop)"
groupadd -rf autologin && gpasswd -a ubuntu autologin
install -m 0644 /tmp/ue-files/lightdm-autologin.conf /etc/lightdm/lightdm.conf.d/50-humanoid.conf
echo /usr/sbin/lightdm > /etc/X11/default-display-manager
systemctl enable lightdm
systemctl set-default graphical.target
install -m 0644 /tmp/ue-files/dcv.conf /etc/dcv/dcv.conf
systemctl enable dcvserver

log "Unreal Engine needs many file watchers"
echo "fs.inotify.max_user_watches=524288" > /etc/sysctl.d/90-unreal.conf

log "Boot and idle scripts"
install -d /opt/humanoid-ue
install -m 0755 /tmp/ue-files/boot.sh /tmp/ue-files/idle.sh /opt/humanoid-ue/
install -m 0644 /tmp/ue-files/humanoid-ue-boot.service /tmp/ue-files/humanoid-ue-idle.service \
  /tmp/ue-files/humanoid-ue-idle.timer /etc/systemd/system/
systemctl enable humanoid-ue-boot.service humanoid-ue-idle.timer

apt-get clean && rm -rf /var/lib/apt/lists/* /tmp/ue-files
log "Done"
# Unreal's Fab plugin signs in through the default browser (xdg-open); without xdg-utils nothing opens.
sudo -u ubuntu HOME=/home/ubuntu xdg-settings set default-web-browser firefox.desktop || true
