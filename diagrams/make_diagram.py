#!/usr/bin/env python3
"""Generate the README architecture diagrams, one SVG per colour scheme.

Two files per diagram rather than one self-switching file: GitHub drops the
`prefers-color-scheme` media query inside an SVG, so the README pairs them
with <picture>, which GitHub does honour.

  public-bastion-{light,dark}.svg   traditional public SSH bastion
  ssm-bastion-{light,dark}.svg      private Systems Manager bastion
  combined-{light,dark}.svg         both, reaching the same two servers

The icons in icons/ are from the official AWS Architecture Icons package.

Arrows point the way the connection is opened. That is why the arrow between
bastion-ssm and Systems Manager points away from the bastion: its agent dials
out, and nothing ever connects in.

Run:  python make_diagram.py
"""

import os
import re

HERE = os.path.dirname(os.path.abspath(__file__))
FONT = "-apple-system, BlinkMacSystemFont, Segoe UI, Helvetica, Arial, sans-serif"

THEMES = {
    "light": {"bg": "#ffffff", "text": "#1f2328", "muted": "#59636e",
              "aws": "#242f3e", "vpc": "#8c4fff", "public": "#7aa116",
              "private": "#00a4a6", "publicfill": "#f3f8e8", "privatefill": "#e9f7f7",
              "admin": "#0969da", "agent": "#d4351c", "fwd": "#1a7f37"},
    "dark": {"bg": "#0d1117", "text": "#e6edf3", "muted": "#9aa4af",
             "aws": "#c8d6e8", "vpc": "#a97bff", "public": "#8fbc26",
             "private": "#1fc0c2", "publicfill": "#151d10", "privatefill": "#0d1f22",
             "admin": "#58a6ff", "agent": "#ff8a70", "fwd": "#3fb950"},
}

ICON = 76          # node icon size
GAP = 8            # space between an icon and an arrow

LINES = {          # kind: (dash, legend text)
    "admin": ("", "Administrator opens this connection"),
    "agent": ("10 7", "SSM Agent opens this connection, outbound only"),
    "fwd":   ("", "Forwarded by the bastion to the private servers"),
}


def esc(s):
    return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")


def icon(name, x, y, size):
    """Place an AWS icon, re-wrapped so it scales to `size`."""
    with open(os.path.join(HERE, "icons", f"{name}.svg"), encoding="utf-8") as fh:
        src = fh.read()
    box = re.search(r'viewBox="([^"]+)"', src).group(1)
    body = re.search(r"<svg[^>]*>(.*)</svg>", src, re.S).group(1)
    body = re.sub(r"<title>.*?</title>", "", body, flags=re.S)
    body = re.sub(r'\sid="[^"]*"', "", body)
    return (f'<svg x="{x}" y="{y}" width="{size}" height="{size}" '
            f'viewBox="{box}">{body}</svg>')


def text(x, y, s, size, colour, weight=400, anchor="middle", halo=None):
    # A halo in the page colour keeps text readable where it crosses a border.
    h = (f'stroke="{halo}" stroke-width="8" stroke-linejoin="round" '
         f'paint-order="stroke" ' if halo else "")
    return (f'<text x="{x}" y="{y}" text-anchor="{anchor}" font-family="{FONT}" '
            f'font-size="{size}" font-weight="{weight}" {h}fill="{colour}">{esc(s)}</text>')


def node(cx, cy, name, title, *subs, halo=False):
    """An icon centred on (cx, cy) with its title and details underneath."""
    def draw(t, theme):
        ic = f"{name}-{theme}" if name == "client" else name
        edge_colour = t["bg"] if halo else None
        out = [icon(ic, cx - ICON / 2, cy - ICON / 2, ICON),
               text(cx, cy + ICON / 2 + 26, title, 21, t["text"], 600,
                    halo=edge_colour)]
        for i, s in enumerate(subs):
            out.append(text(cx, cy + ICON / 2 + 49 + i * 21, s, 16, t["muted"],
                            halo=edge_colour))
        return "".join(out)
    return draw


def group(points, label, colour, icon_name=None, fill=None, dashed=False):
    """An AWS group box. `points` is (x, y, w, h), or a list for an L shape."""
    def draw(t, theme):
        if isinstance(points, tuple):
            x, y, w, h = points
            pts = [(x, y), (x + w, y), (x + w, y + h), (x, y + h)]
        else:
            pts = points
            x, y = pts[0]
        d = "M" + " L".join(f"{a},{b}" for a, b in pts) + " Z"
        dash = ' stroke-dasharray="8 6"' if dashed else ""
        out = [f'<path d="{d}" fill="{t[fill] if fill else "none"}" '
               f'stroke="{t[colour]}" stroke-width="2"{dash}/>']
        tx = x + 14
        if icon_name:
            ic = f"{icon_name}-{theme}" if icon_name == "group-aws" else icon_name
            out.append(icon(ic, x, y, 34))
            tx = x + 44
        out.append(text(tx, y + 23, label, 17, t[colour], 600, "start"))
        return "".join(out)
    return draw


def edge(kind, a, b, label="", lx=None, ly=None):
    """An arrow from the icon at `a` to the icon at `b`, trimmed to their edges."""
    def draw(t, theme):
        (x1, y1), (x2, y2) = a, b
        off = ICON / 2 + GAP
        s = 1 if x2 > x1 else -1
        xa, xb = x1 + s * off, x2 - s * off
        dash = LINES[kind][0]
        da = f' stroke-dasharray="{dash}"' if dash else ""
        out = (f'<path d="M{xa},{y1} L{xb},{y2}" fill="none" stroke="{t[kind]}" '
               f'stroke-width="3.5"{da} marker-end="url(#m_{kind})"/>')
        if label:
            x = lx if lx is not None else (xa + xb) / 2
            y = ly if ly is not None else (y1 + y2) / 2 - 12
            out += text(x, y, label, 17, t[kind], 700)
        return out
    return draw


def render(w, h, alt, parts, kinds, theme):
    t = THEMES[theme]
    out = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" '
           f'viewBox="0 0 {w} {h}" role="img" aria-label="{esc(alt)}"><defs>']
    for k in kinds:
        out.append(f'<marker id="m_{k}" viewBox="0 0 10 10" refX="9" refY="5" '
                   f'markerWidth="4.5" markerHeight="4.5" orient="auto">'
                   f'<path d="M0,0 L10,5 L0,10 z" fill="{t[k]}"/></marker>')
    out.append(f'</defs><rect width="{w}" height="{h}" fill="{t["bg"]}"/>')
    out += [p(t, theme) for p in parts]
    x = 40
    for k in kinds:
        dash, label = LINES[k]
        da = f' stroke-dasharray="{dash}"' if dash else ""
        out.append(f'<path d="M{x},{h - 32} H{x + 56}" stroke="{t[k]}" '
                   f'stroke-width="3.5"{da} marker-end="url(#m_{k})"/>')
        out.append(text(x + 70, h - 26, label, 17, t["text"], 400, "start"))
        x += 110 + len(label) * 8.3
    out.append("</svg>")
    return "".join(out)


# ==============================================================================
# The three diagrams
# ==============================================================================

W = 1500
LAPTOP_X, MID_X, NEAR_X, BASTION_X, SERVER_X = 120, 420, 700, 960, 1330


def public_bastion():
    y, top, bottom = 290, 170, 400
    lap, igw, bas = (LAPTOP_X, y), (MID_X, y), (BASTION_X - 230, y)
    lin, win = (SERVER_X - 100, top), (SERVER_X - 100, bottom)
    return 640, [
        group((260, 20, 1210, 550), "AWS Cloud, us-east-1", "aws", "group-aws"),
        group((MID_X, 75, 1025, 475), "VPC 10.0.0.0/16", "vpc", "group-vpc"),
        group((560, 125, 340, 405), "Public subnet 10.0.1.0/24", "public",
              "group-public-subnet", "publicfill"),
        group((1030, 85, 400, 445), "Private subnet 10.0.2.0/24", "private",
              "group-private-subnet", "privatefill"),
        edge("admin", lap, igw, "SSH 22", 212),
        edge("admin", igw, bas),
        edge("fwd", bas, lin, "TCP 22", 955, 205),
        edge("fwd", bas, win, "TCP 3389", 955, 382),
        node(*lap, "client", "Administrator", "SSH keys stay here"),
        node(*igw, "internet-gateway", "Internet", "gateway", halo=True),
        node(*bas, "ec2", "bastion-public", "Elastic IP, 10.0.1.10",
             "sshd running", "inbound: 22 from admin /32"),
        node(*lin, "ec2", "linux-server", "10.0.2.100, no public IP"),
        node(*win, "ec2", "windows-server", "10.0.2.101, no public IP"),
    ], ("admin", "fwd"), (
        "The administrator opens an SSH connection on port 22 through the "
        "internet gateway to bastion-public, which has an Elastic IP in the "
        "public subnet. The bastion forwards TCP 22 to linux-server and TCP "
        "3389 to windows-server in the private subnet.")


def ssm_bastion():
    y, top, bottom = 290, 170, 400
    lap, ssm, ep, bas = (LAPTOP_X, y), (MID_X, y), (NEAR_X, y), (BASTION_X, y)
    lin, win = (SERVER_X, top), (SERVER_X, bottom)
    return 640, [
        group((260, 20, 1210, 550), "AWS Cloud, us-east-1", "aws", "group-aws"),
        group((560, 75, 885, 475), "VPC 10.0.0.0/16, no NAT gateway", "vpc", "group-vpc"),
        group((585, 125, 835, 405),
              "Private subnet 10.0.2.0/24, no internet route", "private",
              "group-private-subnet", "privatefill"),
        edge("admin", lap, ssm, "HTTPS 443", 211),
        edge("agent", ep, ssm, "443", 510),
        edge("agent", bas, ep, "443"),
        edge("fwd", bas, lin, "TCP 22", 1135, 205),
        edge("fwd", bas, win, "TCP 3389", 1130, 382),
        node(*lap, "client", "Administrator", "IAM sign-in, AWS CLI"),
        node(*ssm, "systems-manager", "Systems Manager", "joins the two", "connections"),
        node(*ep, "vpc-endpoint", "VPC endpoints", "ssm, ssmmessages"),
        node(*bas, "ec2", "bastion-ssm", "10.0.2.10, no public IP",
             "sshd disabled, no key", "inbound rules: none"),
        node(*lin, "ec2", "linux-server", "10.0.2.100"),
        node(*win, "ec2", "windows-server", "10.0.2.101"),
    ], ("admin", "agent", "fwd"), (
        "The administrator connects to AWS Systems Manager over HTTPS. "
        "Separately, SSM Agent on bastion-ssm opens an outbound HTTPS "
        "connection through the VPC endpoints to Systems Manager, which joins "
        "the two. The bastion forwards TCP 22 to linux-server and TCP 3389 to "
        "windows-server. Nothing connects in to the bastion.")


def combined():
    up, low = 235, 575
    lap = (LAPTOP_X, (up + low) / 2)
    igw, pub = (560, up), (BASTION_X, up)
    ssm, ep, bas = (MID_X, low), (NEAR_X, low), (BASTION_X, low)
    lin, win = (SERVER_X, up), (SERVER_X, low)
    return 850, [
        group((260, 20, 1210, 760), "AWS Cloud, us-east-1", "aws", "group-aws"),
        group((560, 75, 885, 685), "VPC 10.0.0.0/16", "vpc", "group-vpc"),
        group((790, 130, 340, 270), "Public subnet 10.0.1.0/24", "public",
              "group-public-subnet", "publicfill"),
        group([(585, 455), (1190, 455), (1190, 130), (1420, 130), (1420, 740), (585, 740)],
              "Private subnet 10.0.2.0/24", "private",
              "group-private-subnet", "privatefill"),
        diagonal_up(lap, igw),
        edge("admin", igw, pub),
        diagonal_down(lap, ssm),
        edge("agent", ep, ssm, "443", 510),
        edge("agent", bas, ep, "443"),
        edge("fwd", pub, lin),
        edge("fwd", pub, win),
        edge("fwd", bas, lin),
        edge("fwd", bas, win),
        node(*lap, "client", "Administrator"),
        node(*igw, "internet-gateway", "Internet", "gateway", halo=True),
        node(*pub, "ec2", "bastion-public", "Elastic IP, 10.0.1.10",
             "sshd running, port 22 open"),
        node(*ssm, "systems-manager", "Systems Manager", "joins the two", "connections"),
        node(*ep, "vpc-endpoint", "VPC endpoints", "ssm, ssmmessages"),
        node(*bas, "ec2", "bastion-ssm", "10.0.2.10, no public IP",
             "sshd disabled, no inbound"),
        node(*lin, "ec2", "linux-server", "10.0.2.100 : 22"),
        node(*win, "ec2", "windows-server", "10.0.2.101 : 3389"),
    ], ("admin", "agent", "fwd"), (
        "Both bastions side by side. Top: the administrator opens SSH through "
        "the internet gateway to bastion-public. Bottom: the administrator "
        "connects to Systems Manager over HTTPS, and SSM Agent on bastion-ssm "
        "dials out to it through the VPC endpoints. Both bastions forward to "
        "the same linux-server on port 22 and windows-server on port 3389.")


def diagonal_up(a, b):
    return edge("admin", a, b, "SSH 22", 300, 290)


def diagonal_down(a, b):
    return edge("admin", a, b, "HTTPS 443", 205, 530)


def main():
    for name, fn in (("public-bastion", public_bastion),
                     ("ssm-bastion", ssm_bastion),
                     ("combined", combined)):
        h, parts, kinds, alt = fn()
        for theme in THEMES:
            path = os.path.join(HERE, f"{name}-{theme}.svg")
            with open(path, "w", encoding="utf-8") as fh:
                fh.write(render(W, h, alt, parts, kinds, theme))
            print(f"  {name}-{theme}.svg")


if __name__ == "__main__":
    main()
