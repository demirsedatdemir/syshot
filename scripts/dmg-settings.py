# dmgbuild settings for the Syshot disk image.
# Invoked by scripts/make-dmg.sh, which passes app and icon via -D.
import os.path

app = defines["app"]  # noqa: F821 (injected by dmgbuild)
app_name = os.path.basename(app)

format = "UDZO"
filesystem = "HFS+"
files = [app]
symlinks = {"Applications": "/Applications"}
icon = defines["icon"]  # noqa: F821

# No background image on purpose: Finder on macOS 26 does not render them,
# and the default background follows light and dark mode, so the icon labels
# stay readable in both.
window_rect = ((200, 160), (540, 360))
default_view = "icon-view"
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
show_icon_preview = False

arrange_by = None
icon_size = 104
text_size = 13
icon_locations = {
    app_name: (150, 160),
    "Applications": (390, 160),
}
