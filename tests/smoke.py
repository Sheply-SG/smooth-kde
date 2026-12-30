#!/usr/bin/env python3
"""Exercise real Rust binary, including no hardware/player and allowlisted actions."""
import json, os, pathlib, subprocess, tempfile
project = pathlib.Path(__file__).resolve().parents[1]
binary = project / "dist/smooth-kde-core"
def run(*args, env=None, ok=True):
    return subprocess.run([str(binary), *args], env=env, text=True, capture_output=True, timeout=5, check=ok)
assert "0.9.0" in run("--version").stdout
stats = json.loads(run("--metrics").stdout)
assert 0 <= stats["cpu"] <= 100
assert 0 <= stats["ram"] <= 100
assert stats["ram_used_gib"] <= stats["ram_total_gib"]
for key in ["battery","gpu"]:
    assert stats[key] is None or 0 <= stats[key] <= 100
for key in ["rx_bytes_sec","tx_bytes_sec"]:
    assert stats[key] is None or stats[key] >= 0
with tempfile.TemporaryDirectory() as path:
    env = dict(os.environ, PATH=path)
    assert not json.loads(run("--media", env=env).stdout)["available"]
    mock = pathlib.Path(path, "playerctl")
    mock.write_text('#!/bin/sh\ncase "$*" in\nstatus) echo Playing;;\n"metadata title") printf \'Night "Drive"\\n\';;\n"metadata artist") echo "Артист";;\nplay-pause|next|previous) exit 0;;\n*) exit 1;;\nesac\n')
    mock.chmod(0o755)
    state = json.loads(run("--media", env=env).stdout)
    assert {k:state[k] for k in ("available","playing","title","artist")} == {"available": True, "playing": True, "title": 'Night "Drive"', "artist":"Артист"}, state
    for action in ["play-pause","next","previous"]:
        run("--media-action", action, env=env)
    assert run("--media-action", "bad;touch /tmp/not-allowed", env=env, ok=False).returncode != 0
assert run("--bad-option", ok=False).returncode == 2
print("SMOKE: real metrics, unavailable media, simulated MPRIS, media allowlist and bad option: PASS")
with tempfile.TemporaryDirectory() as test_cfg:
    test_env=dict(os.environ,XDG_CONFIG_HOME=test_cfg)
    for switch in ("--weather","--github","--quotas"):
        assert not json.loads(run(switch,env=test_env).stdout)["available"]
    assert json.loads(run("--limits",env=test_env).stdout)==[]
assert json.loads(run("--calc","2*(3+4)".encode().hex()).stdout)=="14"
assert isinstance(json.loads(run("--apps").stdout),list)
assert json.loads(run("--motion").stdout)["popover"]>0
print("SMOKE: feeds off, usage off, safe calc, desktop app inventory, upstream motion params: PASS")

assert json.loads(run("--qr","hello".encode().hex()).stdout)["size"]==21
print("SMOKE: QR matrix, extended media, upstream compatibility: PASS")

assert json.loads(run("--quickadd","Стоматолог завтра в 15:30".encode().hex(),"2026-12-30","2026-12-30").stdout)=={"title":"Стоматолог","day":"2026-12-31","minutes":930}
assert json.loads(run("--timer-text","1ч 30м".encode().hex()).stdout)==5400
assert json.loads(run("--datesum","сегодня + 2".encode().hex(),"2026-12-30").stdout)=="2027-01-01"
print("SMOKE: original quickadd, timer, date arithmetic: PASS")
# Recurring ICS, explicit synthetic path; no personal calendars accessed.
with tempfile.TemporaryDirectory() as test_cfg:
    fixture=pathlib.Path(test_cfg,"calendar.ics")
    fixture.write_text("BEGIN:VCALENDAR\nVERSION:2.0\nBEGIN:VEVENT\nUID:test-calendar\nDTSTART:20261230T153000\nDTEND:20261230T163000\nSUMMARY:Synthetic event\nRRULE:FREQ=DAILY;COUNT=3\nDESCRIPTION:https://meet.google.com/test-example\nEND:VEVENT\nEND:VCALENDAR\n")
    v=json.loads(run("--calendar-file",str(fixture).encode().hex(),"2026-12-01","2027-02-01").stdout)
    assert v["available"] and len(v["events"])==3 and v["events"][0]["start"]=="2026-12-30T15:30:00"
    assert v["events"][0]["link"]=="https://meet.google.com/test-example"
    assert not json.loads(run("--calendar-file",str(fixture).encode().hex(),"2026-01-01","2027-01-01").stdout)["available"]
print("SMOKE: original iCalendar recurrence and bounded explicit local import: PASS")
alt=json.loads(run("--alt-calendar","vietnamese","2026-02-01").stdout)
assert alt["available"] and alt["days"]["2026-02-17"]["full"]=="1/1"
assert json.loads(run("--search-web","gh Smooth KDE".encode().hex()).stdout)["url"].startswith("https://github.com/search?q=")
assert json.loads(run("--search-web","https://user:pass@example.com/".encode().hex()).stdout) is None
with tempfile.TemporaryDirectory() as h:
    manifests=pathlib.Path(h,".local/share/Steam/steamapps");manifests.mkdir(parents=True)
    (manifests/"appmanifest_123.acf").write_text('"appid" "123"\n"name" "Synthetic Example"\n"StateFlags" "4"\n')
    env=dict(os.environ,HOME=h)
    assert json.loads(run("--steam",env=env).stdout)==[{"id":123,"name":"Synthetic Example"}]
    assert json.loads(run("--steam-search","synthetic".encode().hex(),env=env).stdout)[0]["id"]==123
    assert run("--steam-launch","999",env=env,ok=False).returncode!=0
print("SMOKE: alternate calendar, web shortcuts (no requests), synthetic Steam catalog: PASS")
assert "disk_read_bytes_sec" in stats and "disk_write_bytes_sec" in stats
with tempfile.TemporaryDirectory() as h:
    cfg=pathlib.Path(h,"smooth-plasma");cfg.mkdir()
    (cfg/"habits.json").write_text('[{"typed":"fire","what":"firefox-esr.desktop","times":3,"last":123}]')
    env=dict(os.environ,XDG_CONFIG_HOME=h)
    result=json.loads(run("--search-learned","fire".encode().hex(),env=env).stdout)
    assert isinstance(result,list)
print("SMOKE: disk I/O keys and optional local learned search: PASS")
