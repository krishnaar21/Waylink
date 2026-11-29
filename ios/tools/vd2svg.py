#!/usr/bin/env python3
"""Turns the Android app's VectorDrawables into SVGs in the iOS asset catalog, so both apps draw the same art.

Run from the repo root:  python3 ios/tools/vd2svg.py
Icons become template images (tinted in code); avatars and art keep their colours.
"""
import json, os, re, sys, xml.etree.ElementTree as ET

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, "android/app/src/main/res/drawable")
OUT = os.path.join(ROOT, "ios/Waylink/Assets.xcassets")
A = "{http://schemas.android.com/apk/res/android}"
AAPT = "{http://schemas.android.com/aapt}"

def colour(v):
    """#RGB, #ARGB, #RRGGBB or #AARRGGBB -> (css colour, opacity)."""
    v = v.strip().lstrip("#")
    if len(v) in (3, 4):
        v = "".join(ch * 2 for ch in v)
    if len(v) == 8:
        a, rgb = int(v[:2], 16) / 255, v[2:]
    else:
        a, rgb = 1.0, v
    return "#" + rgb, round(a, 4)

def num(x):
    return float(x.replace("dp", "").replace("px", ""))

class Conv:
    def __init__(self):
        self.defs = []
        self.n = 0

    def uid(self, p):
        self.n += 1
        return f"{p}{self.n}"

    def gradient(self, g):
        gid = self.uid("g")
        kind = g.get(A + "type", "linear")
        stops = []
        items = g.findall("item")
        if items:
            for it in items:
                c, o = colour(it.get(A + "color"))
                stops.append(f'<stop offset="{it.get(A + "offset")}" stop-color="{c}" stop-opacity="{o}"/>')
        else:
            for k, off in (("startColor", 0), ("centerColor", 0.5), ("endColor", 1)):
                if g.get(A + k):
                    c, o = colour(g.get(A + k))
                    stops.append(f'<stop offset="{off}" stop-color="{c}" stop-opacity="{o}"/>')
        if kind == "radial":
            self.defs.append(f'<radialGradient id="{gid}" gradientUnits="userSpaceOnUse" cx="{g.get(A+"centerX")}" cy="{g.get(A+"centerY")}" r="{g.get(A+"gradientRadius")}">{"".join(stops)}</radialGradient>')
        else:
            self.defs.append(f'<linearGradient id="{gid}" gradientUnits="userSpaceOnUse" x1="{g.get(A+"startX")}" y1="{g.get(A+"startY")}" x2="{g.get(A+"endX")}" y2="{g.get(A+"endY")}">{"".join(stops)}</linearGradient>')
        return f"url(#{gid})"

    def path(self, p):
        at = [f'd="{p.get(A + "pathData")}"']
        fill = p.get(A + "fillColor")
        stroke = p.get(A + "strokeColor")
        for attr in p.findall(AAPT + "attr"):
            g = attr.find("gradient")
            if g is None:
                continue
            if attr.get("name") == "android:fillColor":
                fill = self.gradient(g)
            elif attr.get("name") == "android:strokeColor":
                stroke = self.gradient(g)
        if fill and not fill.startswith("url"):
            c, o = colour(fill)
            o *= float(p.get(A + "fillAlpha", "1"))
            at.append(f'fill="{c}"' + (f' fill-opacity="{round(o,4)}"' if o < 1 else ""))
        elif fill:
            at.append(f'fill="{fill}"')
            if p.get(A + "fillAlpha"):
                at.append(f'fill-opacity="{p.get(A + "fillAlpha")}"')
        else:
            at.append('fill="none"')
        if p.get(A + "fillType", "").lower() == "evenodd":
            at.append('fill-rule="evenodd"')
        sw = p.get(A + "strokeWidth")
        if stroke and sw and float(sw) > 0:
            if stroke.startswith("url"):
                at.append(f'stroke="{stroke}"')
            else:
                c, o = colour(stroke)
                o *= float(p.get(A + "strokeAlpha", "1"))
                at.append(f'stroke="{c}"' + (f' stroke-opacity="{round(o,4)}"' if o < 1 else ""))
            at.append(f'stroke-width="{sw}"')
            cap = p.get(A + "strokeLineCap")
            if cap:
                at.append(f'stroke-linecap="{cap}"')
            join = p.get(A + "strokeLineJoin")
            if join:
                at.append(f'stroke-linejoin="{join}"')
            ml = p.get(A + "strokeMiterLimit")
            if ml:
                at.append(f'stroke-miterlimit="{ml}"')
        return "<path " + " ".join(at) + "/>"

    def children(self, el):
        out = []
        clip = None
        for ch in el:
            tag = ch.tag
            if tag == "path":
                out.append(self.path(ch))
            elif tag == "group":
                out.append(self.group(ch))
            elif tag == "clip-path":
                cid = self.uid("c")
                self.defs.append(f'<clipPath id="{cid}"><path d="{ch.get(A + "pathData")}"/></clipPath>')
                clip = cid
        body = "".join(out)
        return f'<g clip-path="url(#{clip})">{body}</g>' if clip else body

    def group(self, g):
        tx = float(g.get(A + "translateX", 0)); ty = float(g.get(A + "translateY", 0))
        px = float(g.get(A + "pivotX", 0)); py = float(g.get(A + "pivotY", 0))
        sx = float(g.get(A + "scaleX", 1)); sy = float(g.get(A + "scaleY", 1))
        r = float(g.get(A + "rotation", 0))
        t = []
        if tx + px or ty + py:
            t.append(f"translate({tx + px:g},{ty + py:g})")
        if r:
            t.append(f"rotate({r:g})")
        if sx != 1 or sy != 1:
            t.append(f"scale({sx:g},{sy:g})")
        if px or py:
            t.append(f"translate({-px:g},{-py:g})")
        tr = f' transform="{" ".join(t)}"' if t else ""
        alpha = g.get(A + "alpha")
        op = f' opacity="{alpha}"' if alpha else ""
        return f"<g{tr}{op}>{self.children(g)}</g>"

    def svg(self, root):
        vw = root.get(A + "viewportWidth"); vh = root.get(A + "viewportHeight")
        w = num(root.get(A + "width")); h = num(root.get(A + "height"))
        body = self.children(root)
        defs = f"<defs>{''.join(self.defs)}</defs>" if self.defs else ""
        return f'<svg xmlns="http://www.w3.org/2000/svg" width="{w:g}" height="{h:g}" viewBox="0 0 {vw} {vh}">{defs}{body}</svg>\n'

def asset_name(fn):
    """ic_bt_search_duo -> ic_bt_search_duo (asset names keep the Android names)."""
    return fn[:-4]

def main():
    made = 0
    for fn in sorted(os.listdir(SRC)):
        if not fn.endswith(".xml"):
            continue
        root = ET.parse(os.path.join(SRC, fn)).getroot()
        if root.tag != "vector":
            continue
        name = asset_name(fn)
        folder = "Icons" if name.startswith("ic_") else "Art"
        d = os.path.join(OUT, folder, name + ".imageset")
        os.makedirs(d, exist_ok=True)
        with open(os.path.join(d, name + ".svg"), "w") as f:
            f.write(Conv().svg(root))
        props = {"preserves-vector-representation": True}
        if folder == "Icons" and not name.startswith("ic_app_"):
            props["template-rendering-intent"] = "template"
        with open(os.path.join(d, "Contents.json"), "w") as f:
            json.dump({"images": [{"filename": name + ".svg", "idiom": "universal"}], "info": {"author": "xcode", "version": 1}, "properties": props}, f, indent=2)
        made += 1
    for folder in ("Icons", "Art"):
        with open(os.path.join(OUT, folder, "Contents.json"), "w") as f:
            json.dump({"info": {"author": "xcode", "version": 1}, "properties": {"provides-namespace": False}}, f, indent=2)
    print(f"{made} SVGs written")

if __name__ == "__main__":
    main()
