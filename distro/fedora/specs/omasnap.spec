# Omarchy's screenshot and annotation overlay. Omarchy 4.6.1's capture commands run it in place
# of grim, slurp and tensaku-edit.

Name:           omasnap
Version:        1.27.0
Release:        1%{?dist}
Summary:        Screenshot and annotation overlay for Hyprland

# MIT is omasnap's own. The binary embeds the Neucha, JetBrains Mono and Inter fonts (OFL-1.1)
# and Lucide icon shapes (ISC).
License:        MIT AND OFL-1.1 AND ISC
URL:            https://github.com/omacom/omasnap
Source0:        %{url}/archive/refs/tags/v%{version}/%{name}-%{version}.tar.gz

ExclusiveArch:  x86_64

BuildRequires:  cmake >= 3.24
BuildRequires:  ninja-build
BuildRequires:  gcc-c++
BuildRequires:  cmake(Qt6Concurrent) >= 6.8
BuildRequires:  cmake(Qt6Test)
BuildRequires:  cmake(Qt6Widgets)
BuildRequires:  cmake(LayerShellQt)
BuildRequires:  pkgconfig(libdeflate)
BuildRequires:  pkgconfig(wayland-client)
BuildRequires:  wayland-protocols-devel
BuildRequires:  desktop-file-utils
# %%check reads text back out of a picture it draws in Noto Sans, and runs wl-copy.
BuildRequires:  tesseract
BuildRequires:  tesseract-langpack-eng
BuildRequires:  google-noto-sans-fonts
BuildRequires:  wl-clipboard

# Run as programs, so RPM's library scan does not see them.
Requires:       wl-clipboard
Requires:       xdg-utils
Requires:       qt6-qtwayland%{?_isa}
# Copy text out of a screenshot.
Recommends:     tesseract
Recommends:     tesseract-langpack-eng

%description
Omasnap freezes the screen, lets you pick a window or an area, and lets you draw on the picture
before copying or saving it. Tinkero uses it for its screenshot keys.

%prep
%autosetup

%build
%cmake -G Ninja -DOMASNAP_VERSION=%{version}
%cmake_build

%install
%cmake_install

%check
desktop-file-validate %{buildroot}%{_datadir}/applications/%{name}.desktop
export XDG_RUNTIME_DIR=$(mktemp -d)
export QT_FORCE_STDERR_LOGGING=1
%ctest -R omasnap_tests

%files
%license LICENSE
%dir %{_datadir}/licenses/omasnap
%{_datadir}/licenses/omasnap/*-OFL.txt
%{_datadir}/licenses/omasnap/Lucide-ISC.txt
%doc README.md
%{_bindir}/omasnap
%{_datadir}/applications/omasnap.desktop
%{_datadir}/icons/hicolor/scalable/apps/omasnap.svg

%changelog
* Sat Dec 19 2026 Tinkero <noreply@tinkero.invalid> - 1.27.0-1
- Initial package, for Omarchy 4.6.1's screenshot commands.
