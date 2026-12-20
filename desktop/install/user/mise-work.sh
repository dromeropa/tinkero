# Setup default work directory (and tries). A file or a broken link of that name
# is the user's, and no reason to stop setting up at every login.
if [[ -d $HOME/Work || ! -e $HOME/Work && ! -L $HOME/Work ]]; then
  mkdir -p "$HOME/Work/tries"
fi
