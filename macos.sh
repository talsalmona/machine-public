#!/bin/zsh
# Idempotent macOS settings: minimal, fast, dev-focused. Re-run any time.
set -u

echo "== Keyboard & input"
defaults write -g KeyRepeat -int 2
defaults write -g InitialKeyRepeat -int 15
defaults write -g ApplePressAndHoldEnabled -bool false          # key repeat instead of accent popup
defaults write -g NSAutomaticSpellingCorrectionEnabled -bool false
defaults write -g NSAutomaticCapitalizationEnabled -bool false
defaults write -g NSAutomaticPeriodSubstitutionEnabled -bool false
defaults write -g NSAutomaticQuoteSubstitutionEnabled -bool false
defaults write -g NSAutomaticDashSubstitutionEnabled -bool false
defaults write -g NSAutomaticInlinePredictionEnabled -bool false
defaults write -g AppleKeyboardUIMode -int 2                    # tab through all controls

echo "== Finder"
defaults write -g AppleShowAllExtensions -bool true
defaults write com.apple.finder AppleShowAllFiles -bool true
defaults write com.apple.finder ShowPathbar -bool true
defaults write com.apple.finder ShowStatusBar -bool true
defaults write com.apple.finder FXPreferredViewStyle -string Nlsv
defaults write com.apple.finder FXDefaultSearchScope -string SCcf
defaults write com.apple.finder FXEnableExtensionChangeWarning -bool false
defaults write com.apple.finder NewWindowTarget -string PfHm
defaults write com.apple.finder _FXSortFoldersFirst -bool true
defaults write com.apple.desktopservices DSDontWriteNetworkStores -bool true
defaults write com.apple.desktopservices DSDontWriteUSBStores -bool true
chflags nohidden ~/Library

DOCK_APPS=(Ghostty); [ -f ~/machine/machine.local ] && source ~/machine/machine.local
echo "== Dock: only DOCK_APPS from machine.local, always visible, no recents"
defaults write com.apple.dock autohide -bool false
defaults write com.apple.dock autohide-delay -float 0
defaults write com.apple.dock show-recents -bool false
defaults write com.apple.dock tilesize -int 44
defaults write com.apple.dock mru-spaces -bool false            # don't reorder Spaces
defaults write com.apple.dock minimize-to-application -bool true
defaults write com.apple.dock wvous-br-corner -int 1            # disable Quick Note hot corner
if command -v dockutil >/dev/null; then
  dockutil --remove all --no-restart >/dev/null
  for app in $DOCK_APPS; do dockutil --add "/Applications/$app.app" --no-restart >/dev/null; done
fi

echo "== Window manager: no Stage Manager, no widgets on desktop, no click-to-show-desktop"
defaults write com.apple.WindowManager GloballyEnabled -bool false
defaults write com.apple.WindowManager StandardHideWidgets -bool true
defaults write com.apple.WindowManager StageManagerHideWidgets -bool true
defaults write com.apple.WindowManager EnableStandardClickToShowDesktop -bool false
defaults write com.apple.WindowManager EnableTilingByEdgeDrag -bool true

echo "== Siri / Apple Intelligence / suggestions off"
defaults write com.apple.assistant.support "Assistant Enabled" -bool false
defaults write com.apple.Siri StatusMenuVisible -bool false
defaults write com.apple.Siri VoiceTriggerUserEnabled -bool false
defaults write com.apple.CloudSubscriptionFeatures.optIn 545129924 -bool false   # Apple Intelligence opt-in
defaults write com.apple.lookup.shared LookupSuggestionsDisabled -bool true
defaults write com.apple.Spotlight SuggestionsEnabled -bool false 2>/dev/null

echo "== Privacy: ads, analytics, Game Center"
defaults write com.apple.AdLib allowApplePersonalizedAdvertising -bool false
defaults write com.apple.AdLib allowIdentifierForAdvertising -bool false
defaults write com.apple.gamed Disabled -bool true

echo "== Login items: remove ones apps add on their own"
for item in ; do   # names of login items apps add on their own, e.g. Notion
  osascript -e "tell application \"System Events\" to delete login item \"$item\"" >/dev/null 2>&1 || true
done

echo "== Misc"
defaults write com.apple.screencapture location -string "$HOME/Desktop"
defaults write com.apple.screencapture type -string png
defaults write com.apple.screencapture disable-shadow -bool true
defaults write -g NSDocumentSaveNewDocumentsToCloud -bool false    # save locally, not iCloud
defaults write -g NSNavPanelExpandedStateForSaveMode -bool true
defaults write com.apple.TextEdit RichText -bool false
defaults write com.apple.ActivityMonitor ShowCategory -int 0
defaults write com.apple.SoftwareUpdate AutomaticDownload -bool true
defaults write com.apple.commerce AutoUpdate -bool true

echo "== Restart affected UI"
killall Dock Finder SystemUIServer 2>/dev/null
echo "done. Some settings (key repeat, Siri) need logout to fully apply."
