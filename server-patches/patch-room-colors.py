#!/usr/bin/env python3
"""Patch a COPY of the GM3TNA server; never replace the live service."""
import argparse
from pathlib import Path

def patch(src):
    def replace(old, new):
        nonlocal src
        if src.count(old) != 1:
            raise ValueError(f'Expected exactly one anchor: {old[:100]}')
        src = src.replace(old, new, 1)
    replace("const ROOM_SETTINGS_DEFAULTS = {", """const WINDOWS_ROOM_COLOR_DEFAULTS = Object.freeze({
  frame: 0xFF143E45,
  bar: 0xFF27565B,
  uiText: 0xFFFFFFFF,
  chat: 0xFFFFFFFF,
  chatText: 0xFF111827,
  composer: 0xFFFFFFFF,
  composerText: 0xFF111827,
});

function normalizeWindowsRoomColors(raw) {
  const colors = { ...WINDOWS_ROOM_COLOR_DEFAULTS };
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return colors;
  for (const key of Object.keys(colors)) {
    const value = raw[key];
    if (Number.isInteger(value) && value >= 0xFF000000 && value <= 0xFFFFFFFF) {
      colors[key] = value;
    }
  }
  return colors;
}

function mergeWindowsRoomColors(current, update) {
  if (!update || typeof update !== 'object' || Array.isArray(update)) return null;
  const next = normalizeWindowsRoomColors(current);
  for (const [key, value] of Object.entries(update)) {
    if (!Object.prototype.hasOwnProperty.call(WINDOWS_ROOM_COLOR_DEFAULTS, key) ||
        !Number.isInteger(value) || value < 0xFF000000 || value > 0xFFFFFFFF) return null;
    next[key] = value;
  }
  return next;
}

const ROOM_SETTINGS_DEFAULTS = {""")
    replace("    roomColors: normalizeRoomColors(source.roomColors),",
            "    roomColors: normalizeRoomColors(source.roomColors),\n    windowsRoomColors: normalizeWindowsRoomColors(source.windowsRoomColors),")
    replace("    roomColors: { ...(room.settings?.roomColors || ROOM_COLOR_DEFAULTS) },",
            "    roomColors: { ...(room.settings?.roomColors || ROOM_COLOR_DEFAULTS) },\n    windowsRoomColors: normalizeWindowsRoomColors(room.settings?.windowsRoomColors),")
    replace("      let cameraChanged = false;", """      // This branch is behind the existing authenticated settings permission
      // check. Merge only supplied Windows fields; never touch Android colors.
      if (Object.prototype.hasOwnProperty.call(incoming, 'windowsRoomColors')) {
        const nextColors = mergeWindowsRoomColors(next.windowsRoomColors, incoming.windowsRoomColors);
        if (!nextColors) {
          rawSend('error', { code: 'invalid_settings', message: 'ألوان ويندوز غير صالحة' });
          return;
        }
        if (Object.keys(WINDOWS_ROOM_COLOR_DEFAULTS).some(key => nextColors[key] !== next.windowsRoomColors[key])) {
          next.windowsRoomColors = nextColors;
          changed.push('windowsRoomColors');
        }
      }
      let cameraChanged = false;""")
    replace("auditAction: changed.includes('roomColors') ? 'room-colors' : 'settings',",
            "auditAction: changed.some(key => key === 'roomColors' || key === 'windowsRoomColors') ? 'room-colors' : 'settings',")
    return src

if __name__ == '__main__':
    p = argparse.ArgumentParser()
    p.add_argument('source', type=Path)
    p.add_argument('output', type=Path)
    args = p.parse_args()
    if args.source.resolve() == args.output.resolve() or args.output.exists():
        p.error('Choose a new output path; input stays untouched.')
    result = patch(args.source.read_text(encoding='utf-8'))
    with args.output.open('x', encoding='utf-8') as f:
        f.write(result)
    print('Candidate written; live service unchanged.')
