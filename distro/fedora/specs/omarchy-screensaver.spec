# omarchy-screensaver.spec: the screensaver of the desktop, one Wayland overlay per display that
# animates a text drawing. Omarchy made it a program of its own in v4.6; before, it was ttfx in a
# terminal.
#
# The package and the program keep upstream's names, because omarchy-launch-screensaver,
# omarchy-system-lock and the idle service name the program by its path. What a person sees says
# Tinkero: the drawing it falls back to and the line --help starts with.
#
# Built offline against a `cargo vendor` tarball of upstream's Cargo.lock that srpm.sh makes, as
# hyprland-preview-share-picker is. One dependency, the effects library ttfx, comes from git:
# Cargo.lock pins its commit, and %%prep points Cargo at the vendored copy, which %%cargo_prep does
# for crates.io alone.

# v1.3.1
%global commit b3026b63999908bf424eae62194aa95df5e4d24c

Name:           omarchy-screensaver
Version:        1.3.1
Release:        1%{?dist}
Summary:        Screensaver that animates a text drawing on every display

# Its own MIT, and what %%cargo_license_summary says of the crates linked in, ttfx among them.
License:        MIT AND Zlib AND (Apache-2.0 OR MIT) AND (Apache-2.0 WITH LLVM-exception OR Apache-2.0 OR MIT) AND (Apache-2.0 OR MIT OR Zlib)
URL:            https://github.com/omacom/omarchy-screensaver
Source0:        %{url}/archive/%{commit}/%{name}-%{commit}.tar.gz
# Not committed; srpm.sh makes it.
Source1:        %{name}-%{version}-vendor.tar.zst
# branding/logo.txt; tests/test-specs.sh holds the two identical.
Source2:        omarchy-screensaver-logo.txt

ExclusiveArch:  x86_64

BuildRequires:  cargo
BuildRequires:  rust
BuildRequires:  cargo-rpm-macros >= 24
BuildRequires:  gcc
BuildRequires:  pkgconfig
BuildRequires:  pkgconfig(xkbcommon)

# fc-match finds the monospace font it draws with.
Requires:       fontconfig

%description
The screensaver that the Tinkero desktop starts when nobody has touched the
computer for a while. It covers every display and animates a text drawing, the
user's own or Tinkero's, until a key, a click or a movement of the mouse. It
comes from Omarchy.

%prep
%autosetup -n %{name}-%{commit}
%setup -q -T -D -a 1 -n %{name}-%{commit}
%cargo_prep -v vendor
cat >> .cargo/config.toml <<'EOF'

[source."git+https://github.com/omacom/ttfx?tag=v0.5.1"]
git = "https://github.com/omacom/ttfx"
tag = "v0.5.1"
replace-with = "vendored-sources"
EOF
cp -f %{SOURCE2} assets/screensaver.txt
sed -i 's|Omarchy screensaver (Rust|Tinkero screensaver (Rust|' src/options.rs
grep -q 'Tinkero screensaver' src/options.rs
cp -p vendor/ttfx/LICENSE LICENSE.ttfx
cp -p vendor/ttfx/NOTICE NOTICE.ttfx

%build
%cargo_build
%{cargo_license_summary}
%{cargo_license} > LICENSE.dependencies
# The macro reads the slashes in a git crate's address as "OR".
sed -i '/^[^:]*: ttfx /s| OR |/|g' LICENSE.dependencies
grep -F 'MIT: ttfx v0.5.1 (https://github.com/omacom/ttfx?tag=v0.5.1#14ed2742)' LICENSE.dependencies
%{cargo_vendor_manifest}

%install
install -Dm0755 target/release/omarchy-launch-screensaver %{buildroot}%{_prefix}/lib/omarchy-screensaver/omarchy-screensaver

%check
%cargo_test
# The drawing it falls back to, when there is no file of the user's: 60 frames without a display.
HOME=$PWD/no-home %{buildroot}%{_prefix}/lib/omarchy-screensaver/omarchy-screensaver \
  --headless --frames 60 --cols 137 --rows 33 --effect print --seed 1 > frames.txt
cat frames.txt
grep -q '^frames=60 cells=137x33 non_space=[1-9]' frames.txt

%files
%license LICENSE
%license LICENSE.ttfx
%license NOTICE.ttfx
%license LICENSE.dependencies
%license cargo-vendor.txt
%doc README.md
%dir %{_prefix}/lib/omarchy-screensaver
%{_prefix}/lib/omarchy-screensaver/omarchy-screensaver

%changelog
* Sat Dec 19 2026 Tinkero <noreply@tinkero.invalid> - 1.3.1-1
- The screensaver Omarchy v4.6.1 uses, with Tinkero's drawing.
