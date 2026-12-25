#!/usr/bin/env python3
"""Kakeibo design tokens: the single source for app colors.

    python3 scripts/design-tokens.py          # write App/Assets.xcassets/Tokens/*.colorset
    python3 scripts/design-tokens.py --check  # fail if assets are stale or contrast is too low

Values come from the Quiet Paper design (GitHub issue 114, docs/specs/quiet-paper.md): kinari
paper with ink text and a vermilion stamp accent in light mode, "Ink Dark" in dark mode. Where
the prototype's value was too faint to read, it is darker here. Every token has a light and a
dark value;
some also have an Increased Contrast value (System Settings › Accessibility › Display & Text
Size › Increase Contrast), used by iOS automatically.
"""
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS = os.path.join(ROOT, "App", "Assets.xcassets")

# name: (light, dark) or (light, dark, light high contrast, dark high contrast).
# Hex as RRGGBB or RRGGBBAA.
COLORS = {
    # Grounds and surfaces
    "Ground": ("FAF6F0", "11100F"),          # screen background: kinari paper, ink
    "GroundDeep": ("F1EBE2", "0B0A09"),      # behind the design system gallery and photos
    "Surface": ("FFFDF9", "1A1816"),         # boxes, tiles and secondary buttons
    "Field": ("FAF6F0", "11100F"),           # inputs and unselected tiles in a box
    "Track": ("F1EBE2", "24211E"),           # empty bars, disabled buttons, 10% tag
    # Hairlines: translucent ink on paper, opaque and stronger with Increased Contrast.
    "Border": ("241C141C", "FFF8F01A", "857A6E", "7D746B"),
    "BorderStrong": ("241C1438", "FFF8F033", "6E6459", "948A80"),
    "Divider": ("241C141C", "FFF8F01A", "857A6E", "7D746B"),
    # Text
    "Text": ("1A1511", "F4F0EA"),
    "SecondaryText": ("665B50", "A39A90", "4A4138", "D0C8BF"),
    "Pending": ("C4B9AB", "4A443E"),         # disabled chevrons, empty step (decorative)
    # Ink: Save and other main buttons
    "Ink": ("1A1511", "F4F0EA"),
    "OnInk": ("FAF6F0", "11100F"),
    # Vermilion stamp (朱): links, selection and bars (the asset catalog's AccentColor is the
    # app tint), and the slightly brighter fill of the Scan tile
    "AccentColor": ("9E3C24", "F09579"),
    "AccentTint": ("F4E6DD", "35241D"),      # soft fill (selected tiles, notes)
    "Stamp": ("B84A2F", "E57A5B"),
    "OnStamp": ("FFFFFF", "141210"),
    # A switch that is on: iOS draws a white knob, so dark mode cannot use the ivory ink.
    "SwitchOn": ("1A1511", "B85A3F"),
    # States
    "Success": ("2F6B42", "8CC79B"),
    "Destructive": ("A62B22", "FFA699"),     # destructive actions, errors and over budget
    "OnDestructive": ("FFFFFF", "3A0D08"),
    "DestructiveFill": ("FAE6E0", "3D1810"),  # over-budget banner
    "DestructiveText": ("8C2A17", "FFB4A7"),
    "Warning": ("A56A12", "D9A441"),         # "check this field" border, close to budget
    "WarningFill": ("FAEEDC", "33291A"),
    "WarningText": ("824E05", "F4BE5E"),
    # Tax rate tags
    "ReducedRateFill": ("E5EEE2", "1F3326"),
    "ReducedRateText": ("2F6B42", "8CC79B"),
    "StandardRateText": ("5A5046", "BDB4AA"),
    # Brand: ivory, the app icon's light color (kept for anything that needs a light plate).
    "LogoPlate": ("F7F4E9", "F7F4E9"),
    # Overlays
    "Scrim": ("00000073", "0000008C"),       # behind confirm panels
    "Shadow": ("2A1E1224", "00000080"),      # soft elevation
    # Categories: the prototype's colors. Dining, health and shopping are a little darker in
    # light mode (they were under 3:1 on paper); dark mode brightens the three darkest.
    "CategoryGroceries": ("3F9455", "459E5B"),
    "CategoryDining": ("BF6A24", "D47C34"),
    "CategoryHousehold": ("8363C9", "9678D6"),
    "CategoryTransport": ("3B7DC9", "4C8CD6"),
    "CategoryKids": ("CC528D", "CC528D"),
    "CategoryHealth": ("258A81", "2B9E93"),
    "CategoryShopping": ("9C7510", "C4961A"),
    "CategoryUtilities": ("5C6BC0", "7785D6"),
    "CategoryOther": ("78716C", "8F8781"),
}

# (foreground, background, minimum ratio, where it is used). A background written as
# "Over/Under" is `Over` composited on `Under`, for translucent fills (the glass buttons).
TEXT = 4.5    # WCAG AA body text
UI = 3.0      # WCAG AA non-text UI and large text
PAIRS = [
    ("Text", "Ground", TEXT, "body text and titles"),
    ("Text", "Surface", TEXT, "text on cards"),
    ("Text", "Field", TEXT, "input text"),
    ("SecondaryText", "Ground", TEXT, "captions on the ground"),
    ("SecondaryText", "Surface", TEXT, "labels and captions on cards"),
    ("SecondaryText", "GroundDeep", TEXT, "reading screen captions"),
    ("SecondaryText", "Field", TEXT, "placeholders"),
    ("SecondaryText", "Track", TEXT, "disabled button label"),
    ("AccentColor", "Ground", TEXT, "links and text buttons"),
    ("AccentColor", "Surface", TEXT, "links and buttons on cards"),
    ("AccentColor", "AccentTint", TEXT, "selected chip text"),
    ("Text", "AccentTint", TEXT, "notes on a soft vermilion fill"),
    ("OnInk", "Ink", TEXT, "main button label"),
    ("OnStamp", "Stamp", TEXT, "Scan tile label"),
    ("Stamp", "Track", UI, "budget bar on its track"),
    ("Stamp", "Ground", UI, "budget bar and selection marks"),
    ("Destructive", "Track", UI, "over-budget bar on its track"),
    ("Warning", "Track", UI, "close-to-budget bar on its track"),
    ("SwitchOn", "Surface", UI, "a switch that is on"),
    ("Destructive", "Ground", TEXT, "Delete text on the ground"),
    ("Destructive", "Surface", TEXT, "Delete text on a card"),
    ("OnDestructive", "Destructive", TEXT, "destructive confirm label"),
    ("DestructiveText", "DestructiveFill", TEXT, "over-budget banner text"),
    ("Text", "DestructiveFill", TEXT, "over-budget banner title"),
    ("Destructive", "DestructiveFill", UI, "over-budget banner icon"),
    ("Success", "Ground", TEXT, "verified line on the ground"),
    ("Success", "Surface", TEXT, "verified line on a card"),
    ("WarningText", "WarningFill", TEXT, "hint text in a highlighted field"),
    ("WarningText", "Surface", TEXT, "hint text under a field"),
    ("WarningText", "Ground", TEXT, "hint text on the ground"),
    ("Text", "WarningFill", TEXT, "input text in a highlighted field"),
    ("ReducedRateText", "ReducedRateFill", TEXT, "8% tag"),
    ("StandardRateText", "Track", TEXT, "10% tag"),
    ("Ground", "Text", TEXT, "save banner (inverted)"),
    ("Warning", "Surface", UI, "highlight border on a card"),
    ("Warning", "Ground", UI, "highlight border on the ground"),
    ("AccentColor", "Field", UI, "selected chip border"),
] + [(f"Category{c}", bg, UI, f"{c.lower()} category dot on {bg.lower()}")
     for c in ["Groceries", "Dining", "Household", "Transport", "Kids", "Health", "Shopping", "Utilities", "Other"]
     for bg in ["Ground", "Surface"]]

# Increased Contrast must at least keep these pairs at the ratio it adds.
HIGH_CONTRAST_PAIRS = [
    ("SecondaryText", "Ground", 7.0, "captions, increased contrast"),
    ("SecondaryText", "Surface", 6.0, "captions on cards, increased contrast"),
    ("Border", "Ground", UI, "borders, increased contrast"),
    ("BorderStrong", "Ground", UI, "secondary button border, increased contrast"),
]


def rgba(hex_value):
    r, g, b = (int(hex_value[i:i + 2], 16) / 255 for i in (0, 2, 4))
    a = int(hex_value[6:8], 16) / 255 if len(hex_value) == 8 else 1.0
    return r, g, b, a


def composite(over, under):
    """`over` drawn on an opaque `under`, as an opaque hex."""
    r1, g1, b1, a = rgba(over)
    r2, g2, b2, _ = rgba(under)
    mix = [c1 * a + c2 * (1 - a) for c1, c2 in zip((r1, g1, b1), (r2, g2, b2))]
    return "".join(f"{round(c * 255):02X}" for c in mix)


def luminance(hex_value):
    def channel(c):
        return c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4
    r, g, b, _ = rgba(hex_value)
    return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)


def contrast(a, b):
    la, lb = sorted((luminance(a), luminance(b)), reverse=True)
    return (la + 0.05) / (lb + 0.05)


def value(name, index):
    """Index 0 light, 1 dark, 2 light high contrast, 3 dark high contrast (falls back)."""
    values = COLORS[name]
    if index >= 2 and len(values) < 4:
        index -= 2
    return values[index]


def resolve(spec, index, against):
    """A token, or "Over/Under" composited; translucent colors land on `against`."""
    if "/" in spec:
        over, under = spec.split("/")
        return composite(value(over, index), resolve(under, index, against))
    color = value(spec, index)
    return composite(color, against) if len(color) == 8 else color


def colorset(values):
    def entry(hex_value, appearances):
        r, g, b, a = rgba(hex_value)
        item = {
            "color": {
                "color-space": "srgb",
                "components": {"red": f"{r:.3f}", "green": f"{g:.3f}", "blue": f"{b:.3f}", "alpha": f"{a:.3f}"},
            },
            "idiom": "universal",
        }
        if appearances:
            item["appearances"] = appearances
        return item
    dark = {"appearance": "luminosity", "value": "dark"}
    high = {"appearance": "contrast", "value": "high"}
    colors = [entry(values[0], []), entry(values[1], [dark])]
    if len(values) == 4:
        colors += [entry(values[2], [high]), entry(values[3], [dark, high])]
    return {"colors": colors, "info": {"author": "xcode", "version": 1}}


def asset_path(name):
    # AccentColor stays at the catalog root, where Xcode looks for the app's tint.
    folder = ASSETS if name == "AccentColor" else os.path.join(ASSETS, "Tokens")
    return os.path.join(folder, f"{name}.colorset", "Contents.json")


def expected_files():
    files = {asset_path(n): json.dumps(colorset(v), indent=2) + "\n" for n, v in COLORS.items()}
    files[os.path.join(ASSETS, "Tokens", "Contents.json")] = json.dumps(
        {"info": {"author": "xcode", "version": 1}}, indent=2) + "\n"
    return files


def check_contrast():
    failures = []
    modes = (("light", 0), ("dark", 1), ("light, increased contrast", 2), ("dark, increased contrast", 3))
    count = 0
    for pairs, mode_list in ((PAIRS, modes), (HIGH_CONTRAST_PAIRS, modes[2:])):
        for mode, index in mode_list:
            for fg, bg, minimum, use in pairs:
                ground = value("Ground", index)
                back = resolve(bg, index, ground)
                fore = resolve(fg, index, back)
                ratio = contrast(fore, back)
                count += 1
                if ratio < minimum:
                    failures.append(f"{mode}: {fg} on {bg} is {ratio:.2f}:1, needs {minimum}:1 ({use})")
    return failures, count


def main():
    files = expected_files()
    failures, count = check_contrast()
    if "--check" in sys.argv:
        for path, content in files.items():
            if not os.path.exists(path) or open(path).read() != content:
                failures.append(f"{os.path.relpath(path, ROOT)} is stale: run scripts/design-tokens.py")
        for failure in failures:
            print(failure)
        print(f"{count} contrast checks, {len(failures)} problems")
        sys.exit(1 if failures else 0)

    for path, content in files.items():
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w") as f:
            f.write(content)
    print(f"wrote {len(COLORS)} color sets")
    for failure in failures:
        print("WARNING", failure)


if __name__ == "__main__":
    main()
