/* Waybar style — managed by dotfiles repo */

* {
  font-family: "JetBrainsMono Nerd Font", sans-serif;
  font-size: 15px;
  min-height: 0;
}

window#waybar {
  background-color: @@BASE@@;
  color: @@TEXT@@;
  border-bottom: 2px solid @@SURFACE0@@;
}

#workspaces button {
  padding: 0 10px;
  color: @@TEXT@@;
  background: transparent;
  border: none;
  border-radius: 4px;
  margin: 4px 2px;
}

#workspaces button.focused {
  background-color: transparent;
  color: @@BLUE@@;
}

#workspaces button.urgent {
  background-color: @@RED@@;
  color: @@BASE@@;
}

#workspaces button.visible {
  background-color: transparent;
}

#workspaces button:hover {
  background-color: @@SURFACE2@@;
}

#mode {
  padding: 0 8px;
  color: @@RED@@;
  font-weight: bold;
}


#custom-calendar,
#language,
#custom-network,
#pulseaudio,
#battery,
#custom-usb,
#custom-agent-usage,
#custom-settings,
#custom-headless,
#custom-nosleep,
#custom-voice,
#custom-stale-kernel,
#custom-power,
#tray {
  padding: 0 8px;
  margin: 4px 2px;
  border-radius: 4px;
  min-width: 30px;
  color: @@TEXT@@;
}

#custom-agent-usage.low {
  color: @@GREEN@@;
}

#custom-agent-usage.medium {
  color: @@YELLOW@@;
}

#custom-agent-usage.high {
  color: @@RED@@;
}

#custom-agent-usage.error {
  color: @@SURFACE2@@;
}

#custom-settings {
  color: @@SAPPHIRE@@;
}


#custom-calendar {
  color: @@BLUE@@;
  font-weight: bold;
}

#language {
  color: @@LAVENDER@@;
  font-weight: bold;
}

#custom-network {
  color: @@TEAL@@;
}

#pulseaudio {
  color: @@MAUVE@@;
}

#pulseaudio.muted {
  color: @@SUBTEXT0@@;
}

#custom-network.disconnected,
#custom-network.disabled {
  color: @@SUBTEXT0@@;
}

/* A connectivity problem or a weak Wi-Fi signal outranks the VPN highlight:
   it comes later. weak is 6-30%, very-weak 0-5%. */
#custom-network.vpn {
  color: @@GREEN@@;
  background-color: @@SURFACE0@@;
}

/* Per-app routing, not a VPN: same pill, own colour. Wins over .vpn when both. */
#custom-network.proxy {
  color: @@MAUVE@@;
  background-color: @@SURFACE0@@;
}

#custom-network.weak,
#custom-network.portal,
#custom-network.limited {
  color: @@YELLOW@@;
}

/* proxy-down: sing-box died; with the kill switch on, nothing gets out. */
#custom-network.very-weak,
#custom-network.none,
#custom-network.error,
#custom-network.proxy-down {
  color: @@RED@@;
}

#custom-stale-kernel.active {
  color: @@PEACH@@;
}

#custom-stale-kernel.inactive {
  font-size: 0;
  padding: 0;
  margin: 0;
  min-width: 0;
}

#custom-headless.active {
  color: @@YELLOW@@;
}

#custom-headless.inactive {
  font-size: 0;
  padding: 0;
  margin: 0;
  min-width: 0;
}

/* Voice / Audio Mode status (signal 13). Always visible: idle dims to match
   nosleep.inactive; active audio/dictation states highlight by priority. */
#custom-voice.idle {
  color: @@OVERLAY1@@;
}

#custom-voice.audio-on {
  color: @@SKY@@;
}

#custom-voice.audio-muted {
  color: @@PEACH@@;
}

#custom-voice.speaking {
  color: @@GREEN@@;
  font-weight: bold;
}

#custom-voice.recording {
  color: @@RED@@;
  font-weight: bold;
}

#custom-voice.recording-muted {
  color: @@PEACH@@;
  font-weight: bold;
}

#custom-voice.transcribing {
  color: @@YELLOW@@;
}

#custom-voice.error {
  color: @@BASE@@;
  background-color: @@RED@@;
}

/* Stays visible in every state: the case worth noticing is suspend being
   allowed while a remote session is meant to stay reachable. awake stands
   out more: the screen will not lock on its own while it is on. */
#custom-nosleep.active {
  color: @@TEAL@@;
}

#custom-nosleep.awake {
  color: @@PEACH@@;
}

#custom-nosleep.inactive {
  color: @@OVERLAY1@@;
}

#battery {
  color: @@GREEN@@;
}

#battery.warning {
  color: @@YELLOW@@;
}

#battery.critical {
  color: @@RED@@;
}

#battery.charging {
  color: @@GREEN@@;
}

#custom-usb {
  color: @@PEACH@@;
}

#custom-usb.empty {
  font-size: 0;
  margin: 0;
  padding: 0;
  min-width: 0;
}

#custom-power {
  color: @@SUBTEXT0@@;
  font-size: 18px;
}

#tray > .passive {
  -gtk-icon-effect: dim;
}

#tray > .needs-attention {
  -gtk-icon-effect: highlight;
  background-color: @@RED@@;
}

/* Tooltips (stale-kernel, headless, …): match the gtk-widgets popups
   instead of the default GTK3 theme */
tooltip {
  background-color: @@MANTLE@@;
  border: 1px solid @@SURFACE1@@;
  border-radius: 6px;
}

tooltip label {
  color: @@TEXT@@;
  font-size: 13px;
}
