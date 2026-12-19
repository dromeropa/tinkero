# Setup user theme folder and seed the default only when no theme exists yet.
mkdir -p ~/.config/omarchy/themes

if [[ ! -s $HOME/.local/state/omarchy/current/theme.name ]]; then
  omarchy-theme-set "$(omarchy-theme-default)"
fi

# Pi and Fcitx follow the desktop only where the user has set nothing.
if [[ -e ~/.pi/agent/settings.json ]]; then omarchy-theme-set-pi; else omarchy-theme-set-pi --activate; fi
if [[ -e ~/.config/fcitx5/conf/classicui.conf ]]; then omarchy-theme-set-fcitx5; else omarchy-theme-set-fcitx5 --activate; fi

mkdir -p ~/.config/btop/themes
if [[ ! -e ~/.config/btop/themes/current.theme || -L ~/.config/btop/themes/current.theme ]]; then
  ln -snf "$HOME/.local/state/omarchy/current/theme/btop.theme" ~/.config/btop/themes/current.theme
fi
