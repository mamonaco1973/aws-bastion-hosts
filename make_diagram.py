#!/usr/bin/env python3
"""Generate the README diagrams, one SVG per colour scheme each.

Two files rather than one self-switching file: GitHub strips <style> blocks
from inline SVG, so a `prefers-color-scheme` media query inside the document is
silently dropped. The README pairs them with <picture>, which GitHub honours.

  architecture-{light,dark}.svg     both bastions, the same two servers
  public-bastion-{light,dark}.svg   the public SSH bastion on its own
  ssm-bastion-{light,dark}.svg      the private SSM bastion on its own

Arrows point the way each connection is OPENED. That is why the dashed arrows
run from bastion-ssm out to Systems Manager: its agent dials out, and nothing
ever connects in.

Run:  python3 -B make_diagram.py
"""

import os
from html import escape

HERE = os.path.dirname(os.path.abspath(__file__))

# ------------------------------------------------------------------------------
# Geometry and style (shared with the other projects' diagrams)
# ------------------------------------------------------------------------------
NW, NH = 340, 110                          # node width, height
GUTTER = 110                               # between columns: room for a label
MARGIN = 40
COL = [MARGIN + i * (NW + GUTTER) for i in range(5)]
TITLE_PX, SUB_PX, EDGE_PX = 26, 17, 16

THEMES = {
    "dark": {
        "bg": "#0d1117", "panel": "#161b22", "text": "#e6edf3",
        "muted": "#8b949e", "line": "#58a6ff", "purple": "#c39be8",
        "navy": "#c8d6e8", "blue": "#58a6ff", "amber": "#f2c163",
        "green": "#7ee787",
    },
    "light": {
        "bg": "#ffffff", "panel": "#f6f8fa", "text": "#1f2328",
        "muted": "#59636e", "line": "#0969da", "purple": "#8250df",
        "navy": "#475467", "blue": "#0969da", "amber": "#9a6700",
        "green": "#1a7f37",
    },
}

# Lucide icon paths, on a 24-unit grid.
ICONS = {
    "globe": ['<circle cx="12" cy="12" r="10"/>',
              '<path d="M12 2a14.5 14.5 0 0 0 0 20 14.5 14.5 0 0 0 0-20"/>',
              '<path d="M2 12h20"/>'],
    "route": ['<circle cx="6" cy="19" r="3"/>', '<circle cx="18" cy="5" r="3"/>',
              '<path d="M12 19h4.5a3.5 3.5 0 0 0 0-7h-8a3.5 3.5 0 0 1 0-7H12"/>'],
    "network": ['<rect x="16" y="16" width="6" height="6" rx="1"/>',
                '<rect x="2" y="16" width="6" height="6" rx="1"/>',
                '<rect x="9" y="2" width="6" height="6" rx="1"/>',
                '<path d="M5 16v-3a1 1 0 0 1 1-1h12a1 1 0 0 1 1 1v3"/>',
                '<path d="M12 12V8"/>'],
    "monitor": ['<rect width="20" height="14" x="2" y="3" rx="2"/>',
                '<line x1="8" x2="16" y1="21" y2="21"/>',
                '<line x1="12" x2="12" y1="17" y2="21"/>'],
    "terminal": ['<polyline points="4 17 10 11 4 5"/>',
                 '<line x1="12" x2="20" y1="19" y2="19"/>'],
    "lock": ['<rect width="18" height="11" x="3" y="11" rx="2" ry="2"/>',
             '<path d="M7 11V7a5 5 0 0 1 10 0v4"/>'],
}

FONT = "-apple-system, BlinkMacSystemFont, Segoe UI, Helvetica, Arial, sans-serif"

# The three kinds of connection: (colour key, dashed, legend text)
KINDS = {
    "admin": ("line", False, "opened by the administrator"),
    "agent": ("amber", True, "opened by SSM Agent, outbound only"),
    "fwd":   ("green", False, "forwarded by the bastion"),
}

# (colour key, icon, title, subtitle), placed by each diagram below
ADMIN = ("navy", "monitor", "Administrator", "SSH keys and AWS sign-in")
IGW = ("navy", "globe", "Internet gateway", "public subnet 10.0.1.0/24")
PUBLIC = ("amber", "terminal", "bastion-public", "10.0.1.10, public IP, sshd, 22 open")
SSM = ("purple", "route", "Systems Manager", "Session Manager, checks IAM")
ENDPOINTS = ("purple", "network", "VPC endpoints", "ssm and ssmmessages, private")
PRIVATE = ("amber", "lock", "bastion-ssm", "10.0.2.10, no sshd, 0 inbound")
LINUX = ("blue", "terminal", "linux-server", "10.0.2.100, private subnet")
WINDOWS = ("blue", "monitor", "windows-server", "10.0.2.101, private subnet")


def mid(y):
    """Centre line of the row that starts at y."""
    return y + NH / 2


def across(kind, c1, c2, y, label):
    """A straight arrow between neighbouring columns; c1 opens it."""
    if c2 > c1:
        d = f"M{COL[c1] + NW},{y} H{COL[c2] - 5}"
        x = COL[c1] + NW + GUTTER / 2
    else:
        d = f"M{COL[c1]},{y} H{COL[c2] + NW + 5}"
        x = COL[c2] + NW + GUTTER / 2
    return (d, kind, label, x, y - 12, "middle")


def elbow(kind, c1, y1, c2, y2, label, bend, ly):
    """An arrow to the next column on another row, turning at x = bend."""
    d = f"M{COL[c1] + NW},{y1} H{bend} V{y2} H{COL[c2] - 5}"
    return (d, kind, label, COL[c2] - 12, ly, "end")


# ------------------------------------------------------------------------------
# The public bastion
# ------------------------------------------------------------------------------
def public_bastion():
    top, row, low = 40, 125, 210
    bend = COL[2] + NW + 28
    return COL[3] + NW + MARGIN, 410, {
        "admin": (COL[0], row, ADMIN), "igw": (COL[1], row, IGW),
        "bastion": (COL[2], row, PUBLIC),
        "linux": (COL[3], top, LINUX), "windows": (COL[3], low, WINDOWS),
    }, [
        across("admin", 0, 1, mid(row), "SSH :22"),
        across("admin", 1, 2, mid(row), "SSH :22"),
        elbow("fwd", 2, mid(row), 3, mid(top), "TCP :22", bend, mid(top) - 12),
        elbow("fwd", 2, mid(row), 3, mid(low), "TCP :3389", bend, mid(low) + 24),
    ], (
        "An administrator opens SSH on port 22 through the internet gateway to "
        "bastion-public, which has a public IP and runs sshd. The bastion "
        "forwards TCP 22 to linux-server and TCP 3389 to windows-server in the "
        "private subnet.")


# ------------------------------------------------------------------------------
# The SSM bastion
# ------------------------------------------------------------------------------
def ssm_bastion():
    top, row, low = 40, 125, 210
    bend = COL[3] + NW + 28
    return COL[4] + NW + MARGIN, 410, {
        "admin": (COL[0], row, ADMIN), "ssm": (COL[1], row, SSM),
        "endpoints": (COL[2], row, ENDPOINTS), "bastion": (COL[3], row, PRIVATE),
        "linux": (COL[4], top, LINUX), "windows": (COL[4], low, WINDOWS),
    }, [
        across("admin", 0, 1, mid(row), "HTTPS :443"),
        across("agent", 2, 1, mid(row), "HTTPS out"),
        across("agent", 3, 2, mid(row), "HTTPS out"),
        elbow("fwd", 3, mid(row), 4, mid(top), "TCP :22", bend, mid(top) - 12),
        elbow("fwd", 3, mid(row), 4, mid(low), "TCP :3389", bend, mid(low) + 24),
    ], (
        "An administrator connects to AWS Systems Manager over HTTPS. "
        "Separately, SSM Agent on bastion-ssm opens an outbound HTTPS "
        "connection through the ssm and ssmmessages VPC endpoints to Systems "
        "Manager, which joins the two. The bastion forwards TCP 22 to "
        "linux-server and TCP 3389 to windows-server. Nothing connects in to "
        "the bastion, which has no public IP, no sshd and no inbound rules.")


# ------------------------------------------------------------------------------
# Both together: public on top, SSM underneath, the shared servers at the right
# ------------------------------------------------------------------------------
def architecture():
    top, low = 40, 300
    row = (top + low) / 2
    # Three heights on each side, so no two arrows share a line: the direct
    # arrow, the one leaving for the other row and the one arriving from it.
    direct, leave, arrive = 32, 8, 34
    b1, b2 = COL[3] + NW + 32, COL[3] + NW + 62
    return COL[4] + NW + MARGIN, 500, {
        "admin": (COL[0], row, ADMIN),
        "igw": (COL[1], top, IGW), "public": (COL[3], top, PUBLIC),
        "ssm": (COL[1], low, SSM), "endpoints": (COL[2], low, ENDPOINTS),
        "private": (COL[3], low, PRIVATE),
        "linux": (COL[4], top, LINUX), "windows": (COL[4], low, WINDOWS),
    }, [
        (f"M{COL[0] + NW / 2},{row} V{mid(top)} H{COL[1] - 5}", "admin",
         "SSH :22", COL[1] - 65, mid(top) - 12, "middle"),
        (f"M{COL[0] + NW / 2},{row + NH} V{mid(low)} H{COL[1] - 5}", "admin",
         "HTTPS :443", COL[1] - 65, mid(low) + 26, "middle"),
        (f"M{COL[1] + NW},{mid(top)} H{COL[3] - 5}", "admin",
         "SSH :22", COL[2] + NW / 2, mid(top) - 12, "middle"),
        across("agent", 2, 1, mid(low), "HTTPS out"),
        across("agent", 3, 2, mid(low), "HTTPS out"),
        (f"M{COL[3] + NW},{mid(top) - direct} H{COL[4] - 5}", "fwd", ":22",
         COL[3] + NW + GUTTER / 2, mid(top) - direct - 10, "middle"),
        (f"M{COL[3] + NW},{mid(top) + leave} H{b2} V{mid(low) - arrive} "
         f"H{COL[4] - 5}", "fwd", ":3389", b2 + 10, row + NH / 2 + 30, "start"),
        (f"M{COL[3] + NW},{mid(low) - leave} H{b1} V{mid(top) + arrive} "
         f"H{COL[4] - 5}", "fwd", ":22", b1 - 10, row + NH / 2 + 30, "end"),
        (f"M{COL[3] + NW},{mid(low) + direct} H{COL[4] - 5}", "fwd", ":3389",
         COL[3] + NW + GUTTER / 2, mid(low) + direct + 24, "middle"),
    ], (
        "Two bastions reach the same two private servers. On top, an "
        "administrator opens SSH on port 22 through the internet gateway to "
        "bastion-public, which has a public IP and runs sshd. Underneath, the "
        "administrator connects to Systems Manager over HTTPS, and SSM Agent "
        "on bastion-ssm dials out to it through the ssm and ssmmessages VPC "
        "endpoints; that bastion has no public IP, no sshd and no inbound "
        "rules. Each bastion forwards TCP 22 to linux-server and TCP 3389 to "
        "windows-server.")


# ------------------------------------------------------------------------------
# Rendering
# ------------------------------------------------------------------------------
def node_svg(node, t):
    """Render one service box: rounded panel, icon, title, subtitle."""
    x, y, (key, icon, title, sub) = node
    colour = t[key]
    scale = 1.25
    isz = 24 * scale
    ix, iy = x + 20, y + (NH - isz) / 2
    tx = x + 20 + isz + 14
    return "".join([
        f'<rect x="{x}" y="{y}" width="{NW}" height="{NH}" rx="10" ry="10" '
        f'fill="{t["panel"]}" stroke="{colour}" stroke-width="2"/>',
        f'<g transform="translate({ix},{iy}) scale({scale})" fill="none" '
        f'stroke="{colour}" stroke-width="2" stroke-linecap="round" '
        f'stroke-linejoin="round">' + "".join(ICONS[icon]) + "</g>",
        f'<text x="{tx}" y="{y + NH/2 - 4}" font-family="{FONT}" '
        f'font-size="{TITLE_PX}" font-weight="600" fill="{t["text"]}">{escape(title)}</text>',
        f'<text x="{tx}" y="{y + NH/2 + 22}" font-family="{FONT}" '
        f'font-size="{SUB_PX}" fill="{t["muted"]}">{escape(sub)}</text>',
    ])


def path_svg(d, kind, t):
    key, dashed, _ = KINDS[kind]
    dash = ' stroke-dasharray="8 6"' if dashed else ""
    return (f'<path d="{d}" fill="none" stroke="{t[key]}" stroke-width="2"{dash} '
            f'marker-end="url(#a_{kind})"/>')


def label_svg(edge, t):
    """An arrow's label, on a background chip so no line cuts through it."""
    _, kind, label, x, y, anchor = edge
    return (f'<text x="{x}" y="{y}" text-anchor="{anchor}" '
            f'font-family="{FONT}" font-size="{EDGE_PX}" font-weight="600" '
            f'fill="{t[KINDS[kind][0]]}" stroke="{t["bg"]}" stroke-width="6" '
            f'paint-order="stroke">{escape(label)}</text>')


def legend_svg(kinds, y, t):
    """Key: who opens each kind of connection."""
    out, x = [], MARGIN
    for kind in kinds:
        text = KINDS[kind][2]
        out.append(path_svg(f"M{x},{y} H{x + 50}", kind, t))
        out.append(f'<text x="{x + 64}" y="{y + 6}" font-family="{FONT}" '
                   f'font-size="{SUB_PX}" fill="{t["text"]}">{text}</text>')
        x += 110 + len(text) * 9
    return "".join(out)


def build(diagram, t):
    """Assemble one diagram for one theme."""
    w, h, nodes, edges, alt = diagram
    kinds = [k for k in KINDS if any(e[1] == k for e in edges)]
    out = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" '
           f'viewBox="0 0 {w} {h}" role="img" aria-label="{alt}">', "<defs>"]
    for kind in kinds:
        out.append(
            f'<marker id="a_{kind}" viewBox="0 0 10 10" refX="9" refY="5" '
            f'markerWidth="5" markerHeight="5" orient="auto-start-reverse">'
            f'<path d="M0,0 L10,5 L0,10 z" fill="{t[KINDS[kind][0]]}"/></marker>')
    out.append("</defs>")
    out.append(f'<rect width="{w}" height="{h}" fill="{t["bg"]}"/>')
    out += [path_svg(e[0], e[1], t) for e in edges]
    out += [label_svg(e, t) for e in edges]
    out += [node_svg(n, t) for n in nodes.values()]
    out.append(legend_svg(kinds, h - 36, t))
    out.append("</svg>")
    return "".join(out)


def main():
    """Write each diagram's light and dark SVG next to this file."""
    for stem, fn in (("architecture", architecture),
                     ("public-bastion", public_bastion),
                     ("ssm-bastion", ssm_bastion)):
        for name, theme in THEMES.items():
            with open(os.path.join(HERE, f"{stem}-{name}.svg"), "w",
                      encoding="utf-8") as fh:
                fh.write(build(fn(), theme))
            print(f"  {stem}-{name}.svg")


if __name__ == "__main__":
    main()
