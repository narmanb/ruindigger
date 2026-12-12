#!/usr/bin/env python3
"""Build a self-contained, offline V2/V4 seed atlas from real Godot dumps."""
import argparse
import base64
import json
import os
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def png(path):
    return "data:image/png;base64," + base64.b64encode(path.read_bytes()).decode()


def dump(folder, seed, version, contract, reuse):
    path = folder / f"{seed}-v{version}.png"
    log = path.with_suffix(".log")
    if not reuse:
        result = subprocess.run(
            [os.environ.get("GODOT", "godot"), "--headless", "res://tests/gen_dump.tscn",
             "--", f"seed={seed}", f"version={version}", f"contract={contract}", f"out={path}", "lab"],
            cwd=ROOT, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=90,
        )
        log.write_text(result.stdout)
        result.check_returncode()
    lines = log.read_text().splitlines()
    if any("SCRIPT ERROR" in line for line in lines):
        raise RuntimeError(f"Godot failed. See {log}")
    data = json.loads(next(line[4:] for line in lines if line.startswith("LAB ")))
    data["map"] = png(path)
    if version == 4:
        data["fields"] = png(path.with_name(path.stem + "-fields.png"))
    return data


PAGE = """<!doctype html>
<html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width">
<title>Ruin Digger • Seed atlas</title>
<style>
*{box-sizing:border-box}body{background:#100f17;color:#eeeae2;font:15px/1.48 system-ui,sans-serif;
margin:0 auto;max-width:1240px;padding:24px}header{display:flex;align-items:center;justify-content:space-between;
gap:10px;flex-wrap:wrap;border-bottom:1px solid #574837;padding-bottom:16px}
h1{font-size:26px;margin:0}small,summary{color:#ffcb79;font-weight:bold;letter-spacing:.1em}
button,select{border-radius:5px;color:#fbe9cd;border:1px solid #85623f;background:#29232a;padding:8px;
font:inherit}button,summary,select{cursor:pointer}button[aria-pressed=true]{background:#ffcb79;color:#160e11}
main{display:grid;grid-template-columns:minmax(0,2fr) minmax(280px,1fr);gap:24px}h2{font-size:19px}
figure{margin:0}section{display:grid;grid-template-columns:1fr 1fr;gap:8px}figcaption{color:#e7c184;
font-weight:bold;margin:12px 0 5px}img{width:100%;image-rendering:pixelated;background:#17171b}
p{color:#c9c5d2}table{border-collapse:collapse;width:100%;font-variant-numeric:tabular-nums}
td,th{text-align:right;border-bottom:1px solid #393343;padding:7px 0}td:first-child,th:first-child{text-align:left}
th{color:#c3a6e6}details{margin:16px 0}ul{padding-left:19px}li::marker{color:#80d1bd}
@media(max-width:790px){body{padding:12px}main{display:block}h1{font-size:21px}}
</style>
<header><div><small>RUIN DIGGER &nbsp; / &nbsp; WORLD GENERATION</small><h1>Seed atlas</h1></div>
<label>Seed <select id="seed"></select></label><button type="button" aria-pressed="false" id="switch">Show geology</button></header>
<main><div><section><figure><figcaption>V2 &nbsp; · &nbsp; 8A</figcaption><img alt="Legacy terrain" id="old"></figure>
<figure><figcaption id="name"></figcaption><img alt="V4 terrain or its geology" id="new"></figure></section>
<p id="legend"></p></div><aside><h2 id="family"></h2><p id="description"></p>
<table><thead><tr><th>Measurement</th><th>V2</th><th>V4</th></tr></thead><tbody id="metrics"></tbody></table>
<p>Descent uses the starting drill. Ascent includes renewable Rubble Ladders.
Room offset is the farthest side room’s distance from the carved route in cells.</p>
<p>Ore enrichment divides the mean mineral grade at ore by the mean across eligible rock.
Fault opening compares open space near faults with the remaining terrain in percentage points.
The V2 control samples the same field model after generation.</p>
<details open><summary>V4 CONNECTIONS</summary><ul id="links"></ul></details>
<p>Each arrow records a directed movement check on the finished terrain. The vault opens only for the relic check.
The interactive map shows whole worlds, including undiscovered rooms.</p></aside></main>
<script>
const atlas = __DATA__;
const byId = id => document.getElementById(id);
const seed = byId('seed'), toggle = byId('switch');
for(const key of Object.keys(atlas)) seed.add(new Option(key,key));
const rows = [['route_cells','Route samples'],['branch_depth','Room offset'],['landmarks','Landmarks'],
['first_reward','First reward · cells'],['ore_value','Ore value · CR'],['dig_down_s','Descent · s'],
['climb_up_s','Ascent · s'],['water_units','Water · units'],['ore_enrichment','Ore enrichment ×'],
['fault_open_pp','Fault opening · pp'],['traps','Traps'],['traps_sealed','Sealed cells']];
const tips=['Follow the Spore galleries to the fork. Each wing has a separate approach to the vault.',
'A ledged shaft leaves the relay early and reaches one gate directly. The normal fork still reaches both gates.',
'Two bridges let you change wings at different depths. Both wings also reach the vault independently.'];
function render(){
 const [a,b] = atlas[seed.value], fields = toggle.getAttribute('aria-pressed') === 'true';
 byId('old').src=a.map; byId('new').src=fields?b.fields:b.map;
 byId('name').textContent='V4  ·  '+(fields?'Geology':b.name);
 byId('family').textContent=b.name; byId('description').textContent=tips[b.metrics.family];
 byId('legend').textContent=fields?'Right map • Gold shows mineral potential, violet marks faults and white marks ore. Darker areas are open. Blue shows water.':
 'Gold outlines mark new crossings and fault descents. Orange marks landmarks, white marks backbone rooms and blue marks water. Green shading shows where you can go from spawn without drilling.';
 toggle.textContent=fields?'Show terrain':'Show geology';
 byId('metrics').replaceChildren();
 for(const [key,label] of rows){
  const row=byId('metrics').insertRow(); row.insertCell().textContent=label;
  for(const d of [a,b]) row.insertCell().textContent=d.metrics[key].toLocaleString('en-US',{maximumFractionDigits:2});
 }
 byId('links').replaceChildren();
 for(const e of b.edges){
  const item=document.createElement('li');
  item.textContent=e.a.replaceAll('_',' ')+(e.down&&e.up?' ↔ ':' × ')+e.b.replaceAll('_',' ');
  byId('links').append(item);
 }
}
seed.onchange=render;
toggle.onclick=()=>{toggle.setAttribute('aria-pressed',toggle.getAttribute('aria-pressed')!=='true');render()};
render();
</script></html>"""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--seeds", nargs="+", type=int, default=[7, 9, 21])
    parser.add_argument("--contract", type=int, choices=range(4), default=0)
    parser.add_argument("--out", type=Path, default=Path("build/atlas.html"))
    parser.add_argument("--reuse", type=Path, help="use existing SEED-vVERSION dump files")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as tmp:
        atlas = {seed: [dump(args.reuse or Path(tmp), seed, v, args.contract, args.reuse)
                        for v in (2, 4)] for seed in args.seeds}
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(PAGE.replace("__DATA__", json.dumps(atlas).replace("</", "<\\/")))
    print(args.out)


if __name__ == "__main__":
    main()
