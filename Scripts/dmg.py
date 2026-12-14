# SPDX-License-Identifier: GPL-2.0-or-later
# Evaluated as dmgbuild settings from the checkout root.
format = "UDZO"
filesystem = "HFS+"
files = ["dist/NTFS Writer.app"]
symlinks = {"Applications": "/Applications"}
icon_locations = {"NTFS Writer.app": (156, 174), "Applications": (464, 174)}
background = ".build/Install.png"
window_rect = ((160, 160), (620, 364))
icon_size = 108
text_size = 14
icon = "dist/NTFS Writer.app/Contents/Resources/AppIcon.icns"
