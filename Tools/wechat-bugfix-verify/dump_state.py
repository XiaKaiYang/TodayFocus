#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Decode TodayFocus WeChat capture + AI briefing feed state; assert the junk card is gone.

Read-only decoder for the persisted UserDefaults domain com.example.FocusSession:

  TodayFocus.WeChat.LastCapturedContact        String
  TodayFocus.WeChat.RecentCapturedMessages     Data (JSON array of WeChatObservedMessage)
  todayfocus.ai_workspace_briefing_feed_json   Data (JSON AIBriefingFeed, morning feed)
  todayfocus.ai_workspace_evening_feed_json    Data (JSON AIBriefingFeed, evening feed)

The junk-bug signature is a deterministic WeChat card (actionType == "open_wechat", or
categoryBadge containing 微信待办 together with a bubble categoryIcon) whose contact is OCR
symbol soup such as 「•、>C」 and whose checklist items are 公众号 article fragments.

Usage (all read-only):
  dump_state.py                                   print decoded state
  dump_state.py --json-out evidence/state.json    also save machine-readable state
  dump_state.py --prefs evidence/prefs.plist      replay a previously exported plist
  dump_state.py --expect-no-junk                  FAIL if any persisted WeChat card is junk
  dump_state.py --expect-no-wechat-card           FAIL if any deterministic WeChat card exists
  dump_state.py --expect-clean-card               FAIL unless exactly one clean card exists
  dump_state.py --expect-capture-clean            FAIL unless persisted capture is a real chat
  dump_state.py --expect-capture-invalid          FAIL unless persisted capture is empty/junk
  dump_state.py --expect-capture-empty            FAIL unless persisted capture is completely empty
  dump_state.py --ocr-dump PATH                   analyze an OCR dump JSON (text + bboxes)
  dump_state.py --ocr-dump auto                   analyze tmp/wechat-ocr-dump.json if present

Exit codes: 0 all requested assertions pass, 1 an assertion failed, 2 data could not be read.
"""

from __future__ import annotations

import argparse
import datetime as dt
import json
import pathlib
import plistlib
import re
import subprocess
import sys

BUNDLE_ID = "com.example.FocusSession"
CONTACT_KEY = "TodayFocus.WeChat.LastCapturedContact"
MESSAGES_KEY = "TodayFocus.WeChat.RecentCapturedMessages"
MONITORING_KEY = "TodayFocus.WeChat.MonitoringEnabled"
FEED_KEYS = (
    ("morning", "todayfocus.ai_workspace_briefing_feed_json"),
    ("evening", "todayfocus.ai_workspace_evening_feed_json"),
)
REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
DEFAULT_DUMP = REPO_ROOT / "tmp" / "wechat-ocr-dump.json"
REFERENCE_EPOCH = dt.datetime(2001, 1, 1, tzinfo=dt.timezone.utc)
CJK_RANGE = "\u4e00-\u9fff"


class StateError(RuntimeError):
    pass


# ---------------------------------------------------------------- loading


def load_prefs(path_text):
    if path_text:
        path = pathlib.Path(path_text).expanduser()
        if not path.exists():
            raise StateError("prefs plist not found: " + str(path))
        raw = path.read_bytes()
        try:
            value = plistlib.loads(raw)
        except Exception as exc:
            raise StateError("cannot parse prefs plist " + str(path) + ": " + str(exc))
        if not isinstance(value, dict):
            raise StateError("prefs plist root is not a dictionary: " + str(path))
        return value, str(path)

    proc = subprocess.run(
        ["/usr/bin/defaults", "export", BUNDLE_ID, "-"],
        capture_output=True,
    )
    if proc.returncode != 0:
        message = proc.stderr.decode("utf-8", "replace").strip()
        raise StateError("defaults export " + BUNDLE_ID + " failed: " + message)
    try:
        value = plistlib.loads(proc.stdout)
    except Exception as exc:
        raise StateError("cannot parse defaults export output: " + str(exc))
    if not isinstance(value, dict):
        raise StateError("defaults export root is not a dictionary")
    return value, "defaults export " + BUNDLE_ID


def decode_json_value(value):
    if isinstance(value, (dict, list)):
        return value
    if isinstance(value, bytes):
        for encoding in ("utf-8", "utf-16", "utf-16-le"):
            try:
                text = value.decode(encoding)
            except (UnicodeDecodeError, LookupError):
                continue
            try:
                return json.loads(text)
            except ValueError:
                continue
        return None
    if isinstance(value, str):
        try:
            return json.loads(value)
        except ValueError:
            return None
    return None


def fmt_reference_date(value):
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        return None
    try:
        moment = REFERENCE_EPOCH + dt.timedelta(seconds=float(value))
    except (OverflowError, ValueError):
        return None
    return moment.astimezone().strftime("%Y-%m-%d %H:%M:%S")


def decode_messages(raw):
    decoded = decode_json_value(raw)
    if not isinstance(decoded, list):
        return []
    messages = []
    for item in decoded:
        if isinstance(item, str):
            messages.append({"chatTitle": None, "text": item, "timestamp": None})
        elif isinstance(item, dict):
            messages.append(
                {
                    "chatTitle": item.get("chatTitle"),
                    "text": str(item.get("text") or ""),
                    "timestamp": fmt_reference_date(item.get("timestamp")),
                }
            )
    return messages


# ---------------------------------------------------------------- junk heuristics

LEADING_NOISE = re.compile(r"^\s*[•·…、>»§★☆◆◇■□▪▫◦●○▶►]+")
ARTICLE_MARKERS = (
    "公众号",
    "写留言",
    "阅读原文",
    "视频号",
    "责任编辑",
    "长按识别",
    "扫码关注",
    "点击上方",
    "关注我们",
    "原文链接",
)
PUBLISH_METADATA = re.compile(
    r"\d{4}\s*年\s*\d{1,2}\s*月\s*\d{1,2}\s*日\s*\d{1,2}\s*[：:]\s*\d{2}"
)
COUNT_LINE = re.compile(r"^\d+\s*\d+\s*人$")
ELLIPSIS_SYMBOL_NOISE = re.compile(
    r"…{1,2}\s*[^\sA-Za-z0-9" + CJK_RANGE + r"，。！？；：、,.!?;:()（）\[\]“”‘’\-]"
)
UI_LABELS = frozenset(
    [
        "微信",
        "通讯录",
        "收藏",
        "聊天",
        "朋友圈",
        "看一看",
        "搜一搜",
        "小程序",
        "设置",
        "文件传输助手",
        "搜索",
        "公众号",
        "问AI",
        "发送",
        "主页",
        "聊天记录",
    ]
)
CONTACT_JUNK_CHARS = re.compile(r"[•·…、>«»§★☆◆◇■□▪▫◦●○▶►|\\/]")
STRONG_JUNK_PREFIXES = (
    "article marker",
    "article publish-metadata",
    "leading OCR bullet",
    "UI count line",
    "WeChat AI-button",
    "WeChat UI label",
    "OCR ellipsis/symbol",
    "symbol-only",
)


def meaningful_count(text):
    return sum(1 for character in text if character.isalnum())


def text_problems(text):
    problems = []
    if not isinstance(text, str) or not text.strip():
        return ["empty/missing text"]
    stripped = text.strip()
    if LEADING_NOISE.match(stripped):
        problems.append("leading OCR bullet/symbol noise")
    for marker in ARTICLE_MARKERS:
        if marker in stripped:
            problems.append("article marker: " + marker)
    if PUBLISH_METADATA.search(stripped):
        problems.append("article publish-metadata line")
    if COUNT_LINE.match(stripped) or re.fullmatch(r"\d+\s+\d+", stripped):
        problems.append("UI count line")
    if re.search(r"问\s*AI|•问AI", stripped):
        problems.append("WeChat AI-button OCR noise")
    if stripped in UI_LABELS:
        problems.append("WeChat UI label")
    if ELLIPSIS_SYMBOL_NOISE.search(stripped):
        problems.append("OCR ellipsis/symbol noise")
    compact = re.sub(r"\s+", "", stripped)
    if compact:
        if len(compact) <= 3 and meaningful_count(compact) == 0:
            problems.append("symbol-only fragment")
        ratio = meaningful_count(compact) / len(compact)
        if ratio < 0.5:
            problems.append("low meaningful-character ratio (%.2f)" % ratio)
    return problems


def is_substantive(text):
    if not isinstance(text, str):
        return False
    compact = re.sub(r"\s+", "", text)
    if meaningful_count(compact) < 6:
        return False
    for problem in text_problems(text):
        if problem.startswith(STRONG_JUNK_PREFIXES):
            return False
    return True


def contact_problems(contact):
    problems = []
    if not isinstance(contact, str) or not contact.strip():
        return ["contact missing/empty"]
    stripped = contact.strip()
    if len(stripped) < 2:
        problems.append("contact too short (%d chars)" % len(stripped))
    if len(stripped) > 24:
        problems.append("contact too long (%d chars)" % len(stripped))
    if CONTACT_JUNK_CHARS.search(stripped):
        problems.append("contact contains OCR symbol junk")
    if re.search(r"[\r\n\t]", stripped):
        problems.append("contact contains newline/tab")
    if stripped in UI_LABELS:
        problems.append("contact is a WeChat UI label: " + stripped)
    if re.search(r"\.\.\.$|…$", stripped):
        problems.append("contact looks truncated")
    compact = re.sub(r"\s+", "", stripped)
    meaningful = meaningful_count(compact)
    if compact and meaningful == 0:
        problems.append("contact has no letters/CJK")
    elif compact and meaningful / len(compact) < 0.6:
        problems.append("contact symbol ratio too high (%.2f)" % (meaningful / len(compact)))
    return problems


def extract_contact_from_title(title):
    if not isinstance(title, str):
        return None
    match = re.search(r"与[「『](.+?)[」』]", title)
    if match:
        return match.group(1).strip()
    match = re.search(r"[「『](.+?)[」』]", title)
    if match:
        return match.group(1).strip()
    return None


# ---------------------------------------------------------------- state analysis


def deterministic_wechat_cards(cards):
    found = []
    for index, card in enumerate(cards):
        if not isinstance(card, dict):
            continue
        action_type = card.get("actionType")
        badge = str(card.get("categoryBadge") or "")
        icon = str(card.get("categoryIcon") or "")
        deterministic = action_type == "open_wechat"
        if not deterministic and action_type is None and "微信待办" in badge:
            if "bubble" in icon or "微信" in badge:
                deterministic = True
        if deterministic:
            found.append((index, card))
    return found


def analyze_wechat_card(index, card):
    title = str(card.get("title") or "")
    contact = extract_contact_from_title(title)
    raw_items = card.get("checklistItems") or []
    item_titles = []
    if isinstance(raw_items, list):
        for item in raw_items:
            if isinstance(item, dict):
                item_titles.append(str(item.get("title") or ""))
            elif isinstance(item, str):
                item_titles.append(item)
    problems = []
    if not title:
        problems.append("card has no title")
    if contact is None:
        problems.append("card title does not expose a 「contact」")
    else:
        problems.extend("contact: " + problem for problem in contact_problems(contact))
    problems.extend("title: " + problem for problem in text_problems(title))
    if len(item_titles) < 2:
        problems.append("fewer than 2 checklist items (%d)" % len(item_titles))
    for position, item_title in enumerate(item_titles):
        problems.extend("item[%d]: %s" % (position, problem) for problem in text_problems(item_title))
        if not is_substantive(item_title):
            problems.append("item[%d] is not a substantive message: %r" % (position, item_title))
    return {
        "index": index,
        "id": card.get("id"),
        "kind": card.get("kind"),
        "actionType": card.get("actionType"),
        "categoryBadge": card.get("categoryBadge"),
        "title": title,
        "contact": contact,
        "itemTitles": item_titles,
        "problems": problems,
        "verdict": "CLEAN" if not problems else "JUNK",
    }


def analyze_capture(prefs):
    contact = prefs.get(CONTACT_KEY)
    messages = decode_messages(prefs.get(MESSAGES_KEY))
    problems = []
    if not isinstance(contact, str) or not contact.strip():
        if messages:
            problems.append("messages persisted but contact is missing")
    else:
        problems.extend("contact: " + problem for problem in contact_problems(contact))
    if messages and len(messages) < 2:
        problems.append("only %d persisted message(s)" % len(messages))
    for position, message in enumerate(messages):
        problems.extend("message[%d]: %s" % (position, problem) for problem in text_problems(message["text"]))
    if not messages and (not isinstance(contact, str) or not contact.strip()):
        verdict = "EMPTY"
    elif problems:
        verdict = "JUNK"
    else:
        verdict = "CLEAN"
    return {
        "contact": contact,
        "contactKeyPresent": CONTACT_KEY in prefs,
        "messagesKeyPresent": MESSAGES_KEY in prefs,
        "messages": messages,
        "monitoringEnabled": prefs.get(MONITORING_KEY),
        "problems": problems,
        "verdict": verdict,
    }


def analyze_feed(name, key, prefs):
    raw = prefs.get(key)
    decoded = decode_json_value(raw)
    feed = {
        "name": name,
        "key": key,
        "present": key in prefs,
        "decodable": isinstance(decoded, dict),
        "generatedAt": None,
        "cardCount": 0,
        "cards": [],
        "wechatCards": [],
    }
    if not isinstance(decoded, dict):
        return feed
    feed["generatedAt"] = fmt_reference_date(decoded.get("generatedAt"))
    cards = decoded.get("cards") or []
    if not isinstance(cards, list):
        cards = []
    feed["cardCount"] = len(cards)
    for index, card in enumerate(cards):
        if not isinstance(card, dict):
            continue
        feed["cards"].append(
            {
                "index": index,
                "id": card.get("id"),
                "kind": card.get("kind"),
                "actionType": card.get("actionType"),
                "categoryBadge": card.get("categoryBadge"),
                "categoryIcon": card.get("categoryIcon"),
                "title": str(card.get("title") or ""),
            }
        )
    for index, card in deterministic_wechat_cards(cards):
        feed["wechatCards"].append(analyze_wechat_card(index, card))
    return feed


# ---------------------------------------------------------------- assertions


def assertion(result_name, failures):
    if failures:
        print("ASSERTION " + result_name + ": FAIL")
        for failure in failures:
            print("  - " + failure)
    else:
        print("ASSERTION " + result_name + ": PASS")
    return failures


def check_no_junk(feeds):
    failures = []
    for feed in feeds:
        if not feed["decodable"]:
            failures.append("%s: feed key %s missing or undecodable" % (feed["name"], feed["key"]))
            continue
        for card in feed["wechatCards"]:
            if card["problems"]:
                failures.append(
                    "%s: junk WeChat card at index %d (contact=%r): %s"
                    % (feed["name"], card["index"], card["contact"], "; ".join(card["problems"]))
                )
    return failures


def check_no_wechat_card(feeds):
    failures = []
    for feed in feeds:
        for card in feed["cards"]:
            action_type = card.get("actionType")
            badge = str(card.get("categoryBadge") or "")
            title = str(card.get("title") or "")
            if action_type == "open_wechat" or "微信待办" in badge or "微信待办" in title:
                failures.append(
                    "%s: WeChat card still present at index %d (actionType=%r badge=%r title=%r)"
                    % (feed["name"], card["index"], action_type, badge, title)
                )
        for card in feed["wechatCards"]:
            entry = "%s: deterministic WeChat card at index %d: %r" % (feed["name"], card["index"], card["title"])
            if entry not in failures:
                failures.append(entry)
    return failures


def check_absent_strings(prefs, needles):
    failures = []
    blobs = []
    for name, key in FEED_KEYS:
        decoded = decode_json_value(prefs.get(key))
        if decoded is not None:
            blobs.append((name + " feed", json.dumps(decoded, ensure_ascii=False)))
    for message in decode_messages(prefs.get(MESSAGES_KEY)):
        blobs.append(("RecentCapturedMessages", message["text"]))
    contact = prefs.get(CONTACT_KEY)
    if isinstance(contact, str):
        blobs.append(("LastCapturedContact", contact))
    for needle in needles:
        for label, blob in blobs:
            if needle in blob:
                failures.append("forbidden string %r found in %s" % (needle, label))
    return failures


def check_card_counts(feeds, specs):
    failures = []
    by_name = {}
    for feed in feeds:
        by_name[feed["name"]] = feed
    for spec in specs:
        name, separator, count_text = spec.partition(":")
        if separator != ":" or not count_text.isdigit():
            failures.append("bad --expect-card-count spec %r (want name:count)" % (spec,))
            continue
        feed = by_name.get(name)
        if feed is None:
            failures.append("unknown feed name %r for --expect-card-count" % (name,))
            continue
        if not feed["decodable"]:
            failures.append("%s: feed key missing or undecodable" % (name,))
            continue
        expected_count = int(count_text)
        if feed["cardCount"] != expected_count:
            failures.append(
                "%s: expected %d cards, found %d" % (name, expected_count, feed["cardCount"])
            )
    return failures


def check_clean_card(feeds):
    failures = []
    for feed in feeds:
        if not feed["decodable"]:
            failures.append("%s: feed key missing or undecodable" % feed["name"])
            continue
        if len(feed["wechatCards"]) != 1:
            failures.append(
                "%s: expected exactly 1 WeChat card, found %d" % (feed["name"], len(feed["wechatCards"]))
            )
        for card in feed["wechatCards"]:
            failures.extend("%s: %s" % (feed["name"], problem) for problem in card["problems"])
    return failures


def check_capture_clean(capture):
    failures = []
    if capture["verdict"] == "EMPTY":
        failures.append("no WeChat capture persisted (expected a real chat snapshot)")
    elif capture["verdict"] == "JUNK":
        failures.extend("junk capture: " + problem for problem in capture["problems"])
    if len(capture["messages"]) < 2:
        failures.append("fewer than 2 persisted messages")
    return failures


def check_capture_invalid(capture):
    if capture["verdict"] == "CLEAN":
        return ["persisted capture looks like a valid chat but should be empty/junk for this scenario"]
    return []


def check_capture_empty(capture):
    failures = []
    if capture["verdict"] != "EMPTY":
        failures.append(
            "expected empty persisted capture (no contact, no messages), got verdict %s (contact=%r, messages=%d)"
            % (capture["verdict"], capture["contact"], len(capture["messages"]))
        )
    if capture.get("contactKeyPresent") and capture.get("contact"):
        failures.append("LastCapturedContact is still persisted: %r" % (capture["contact"],))
    return failures


# ---------------------------------------------------------------- printing


def print_capture(capture):
    print("")
    print("=== WeChat capture (UserDefaults) ===")
    print("monitoringEnabled=" + repr(capture["monitoringEnabled"]))
    print("contact=" + repr(capture["contact"]))
    print("messages=" + str(len(capture["messages"])))
    for position, message in enumerate(capture["messages"]):
        problems = text_problems(message["text"])
        suffix = ""
        if problems:
            suffix = "  [junk: " + "; ".join(problems) + "]"
        stamp = message.get("timestamp") or "?"
        print("  [%2d] %s %r%s" % (position, stamp, message["text"], suffix))
    print("capture_verdict=" + capture["verdict"])
    print("contact_key_present=%s messages_key_present=%s"
          % (capture.get("contactKeyPresent"), capture.get("messagesKeyPresent")))
    for problem in capture["problems"]:
        print("  capture_problem: " + problem)


def print_feed(feed):
    print("")
    print("=== AI briefing feed '" + feed["name"] + "' (" + feed["key"] + ") ===")
    print("present=%s decodable=%s generatedAt=%s cards=%d wechatCards=%d"
          % (feed["present"], feed["decodable"], feed["generatedAt"], feed["cardCount"], len(feed["wechatCards"])))
    wechat_indexes = set(card["index"] for card in feed["wechatCards"])
    for card in feed["cards"]:
        marker = " <- WECHAT" if card["index"] in wechat_indexes else ""
        print("  [%d] kind=%s actionType=%s badge=%r title=%r%s"
              % (card["index"], card["kind"], card["actionType"], card["categoryBadge"], card["title"], marker))
    for card in feed["wechatCards"]:
        print("  WeChat card[%d] verdict=%s contact=%r" % (card["index"], card["verdict"], card["contact"]))
        for position, item_title in enumerate(card["itemTitles"]):
            print("    item[%d] %r" % (position, item_title))
        for problem in card["problems"]:
            print("    problem: " + problem)


# ---------------------------------------------------------------- OCR dump analysis


def collect_entries(value, depth=0, path=""):
    entries = []
    if depth > 8:
        return entries
    if isinstance(value, dict):
        for key, child in value.items():
            entries.append((str(key), child, path))
            if isinstance(child, (dict, list)):
                entries.extend(collect_entries(child, depth + 1, path + "/" + str(key)))
    elif isinstance(value, list):
        for item in value[:200]:
            if isinstance(item, dict):
                entries.extend(collect_entries(item, depth + 1, path + "[]"))
    return entries


def find_first_scalar(entries, names):
    wanted = set(name.lower() for name in names)
    for key, value, _ in entries:
        if key.lower() in wanted and isinstance(value, (str, int, float)) and not isinstance(value, bool):
            return value
    return None


def extract_window_size(entries):
    # 1. explicit size containers, e.g. "windowSize": {"width": 1079, "height": 933}
    names = set(
        "windowsize window_size windowframe window_frame window screensize screen_size screenshot_size size".split()
    )
    for key, value, _ in entries:
        if key.lower() not in names:
            continue
        width = height = None
        if isinstance(value, dict):
            lowered = dict((str(k).lower(), v) for k, v in value.items())
            width = lowered.get("width") or lowered.get("w")
            height = lowered.get("height") or lowered.get("h")
        elif isinstance(value, (list, tuple)) and len(value) >= 2:
            width, height = value[0], value[1]
        if isinstance(width, (int, float)) and isinstance(height, (int, float)):
            if float(width) > 200 and float(height) > 200:
                return (float(width), float(height))

    # 2. flat scalar pairs as written by WeChatBridgeService.writeDiagnosticDumpIfNeeded:
    #    "windowWidth": 1079, "windowHeight": 933 (top level and per attempt)
    widths = {}
    heights = {}
    for key, value, path in entries:
        lowered = key.lower()
        if isinstance(value, bool) or not isinstance(value, (int, float)):
            continue
        if lowered in ("windowwidth", "window_width"):
            widths[path] = float(value)
        elif lowered in ("windowheight", "window_height"):
            heights[path] = float(value)
    top_level = widths.get("")
    if top_level is not None and heights.get("") is not None:
        if top_level > 200 and heights[""] > 200:
            return (top_level, heights[""])
    for path, height in heights.items():
        width = widths.get(path)
        if width is not None and width > 200 and height > 200:
            return (width, height)
    return None


def normalize_bbox(value, window_size):
    if isinstance(value, dict):
        lowered = dict((str(k).lower(), v) for k, v in value.items())

        def number(names):
            for name in names:
                candidate = lowered.get(name)
                if isinstance(candidate, (int, float)) and not isinstance(candidate, bool):
                    return float(candidate)
            return None

        x = number(("x", "left", "minx"))
        y = number(("y", "top", "miny", "bottom"))
        width = number(("width", "w"))
        height = number(("height", "h"))
        max_x = number(("maxx", "right"))
        max_y = number(("maxy", "bottom"))
        if width is None and x is not None and max_x is not None:
            width = max_x - x
        if height is None and y is not None and max_y is not None:
            height = max_y - y
        if x is None or y is None or width is None or height is None:
            return None
        box = [x, y, width, height]
    elif isinstance(value, (list, tuple)) and len(value) >= 4:
        try:
            box = [float(value[0]), float(value[1]), float(value[2]), float(value[3])]
        except (TypeError, ValueError):
            return None
    else:
        return None
    if any(abs(component) > 1.5 for component in box):
        if window_size:
            width_px, height_px = window_size
            if width_px and height_px:
                box = [
                    box[0] / width_px,
                    box[1] / height_px,
                    box[2] / width_px,
                    box[3] / height_px,
                ]
                return {"box": box, "normalized": True, "wasPixels": True}
        return {"box": box, "normalized": False, "wasPixels": True}
    return {"box": box, "normalized": True, "wasPixels": False}


def extract_observations(entries):
    names = set(
        "observations ocr_observations ocrresults textobservations lines textlines regions blocks".split()
    )

    def named_lists(only_top_level):
        found = []
        for key, value, path in entries:
            if key.lower() not in names or not isinstance(value, list) or not value:
                continue
            if only_top_level and path != "":
                continue
            found.append(value)
        return found

    # The real dump keeps the CHOSEN attempt's lines at the top level and repeats every
    # attempt under "attempts"; prefer the top-level "lines" so the analysis matches the
    # classification the app actually used.
    candidates = named_lists(True) or named_lists(False)
    for value in candidates:
        observations = []
        for item in value:
            if isinstance(item, str):
                observations.append({"text": item, "confidence": None, "bbox": None})
                continue
            if not isinstance(item, dict):
                continue
            lowered = dict((str(k).lower(), v) for k, v in item.items())
            text = None
            for name in ("text", "string", "value", "content", "title", "line"):
                if isinstance(lowered.get(name), str):
                    text = lowered[name]
                    break
            if text is None:
                continue
            confidence = None
            for name in ("confidence", "conf", "score", "probability"):
                if isinstance(lowered.get(name), (int, float)) and not isinstance(lowered.get(name), bool):
                    confidence = float(lowered[name])
                    break
            bbox = None
            for name in ("boundingbox", "bbox", "box", "rect", "frame", "region"):
                if name in lowered:
                    bbox = lowered[name]
                    break
            if bbox is None:
                # flat schema: {"text": ..., "x": 0.1, "y": 0.8, "w": 0.2, "h": 0.04, "confidence": ...}
                flat_x = lowered.get("x")
                flat_y = lowered.get("y")
                flat_width = lowered.get("w")
                if flat_width is None:
                    flat_width = lowered.get("width")
                flat_height = lowered.get("h")
                if flat_height is None:
                    flat_height = lowered.get("height")
                numbers = (flat_x, flat_y, flat_width, flat_height)
                if all(isinstance(number, (int, float)) and not isinstance(number, bool) for number in numbers):
                    bbox = {
                        "x": float(flat_x),
                        "y": float(flat_y),
                        "width": float(flat_width),
                        "height": float(flat_height),
                    }
            observations.append({"text": text, "confidence": confidence, "bbox": bbox})
        if observations:
            return observations
    return []


def extract_full_text(entries):
    names = set("fulltext rawtext ocrtext recognizedtext text".split())
    best = ""
    for key, value, _ in entries:
        if key.lower() in names and isinstance(value, str) and len(value) > len(best):
            best = value
    return best or None


def extract_capture_kind(entries):
    for key, value, _ in entries:
        if key.lower() in ("kind", "capturekind", "capture_kind", "classification", "capturetype", "resultkind"):
            if isinstance(value, str) and value.strip():
                return value.strip()
    return None


def extract_contact_field(entries):
    wanted = set("contact contactname contact_name chatcontact chattitle header headertitle".split())
    for key, value, _ in entries:
        if key.lower() in wanted and isinstance(value, str) and value.strip():
            return value.strip()
    return None


def extract_message_list(entries):
    names = set("messages capturedmessages message_list chatmessages chatsnapshot".split())
    for key, value, _ in entries:
        if key.lower() not in names or not isinstance(value, list):
            continue
        messages = []
        for item in value:
            if isinstance(item, str):
                messages.append(item)
            elif isinstance(item, dict):
                for name in ("text", "string", "value", "content"):
                    if isinstance(item.get(name), str):
                        messages.append(item[name])
                        break
        return messages
    return None


def extract_bool(entries, names):
    wanted = set(name.lower() for name in names)
    for key, value, _ in entries:
        if key.lower() in wanted and isinstance(value, bool):
            return value
    return None


def extract_attempts(entries):
    def lists(only_top_level):
        found = []
        for key, value, path in entries:
            if key.lower() not in ("attempts", "captureattempts", "windows"):
                continue
            if not isinstance(value, list) or not value:
                continue
            if only_top_level and path != "":
                continue
            found.append(value)
        return found

    candidates = lists(True) or lists(False)
    for value in candidates:
        attempts = []
        for item in value:
            if not isinstance(item, dict):
                continue
            lowered = dict((str(k).lower(), v) for k, v in item.items())
            width = lowered.get("windowwidth")
            if width is None:
                width = lowered.get("width")
            height = lowered.get("windowheight")
            if height is None:
                height = lowered.get("height")
            line_list = lowered.get("lines")
            attempt_messages = lowered.get("messages")
            result_kind = lowered.get("resultkind")
            if result_kind is None:
                result_kind = lowered.get("kind")
            attempts.append(
                {
                    "windowTitle": str(lowered.get("windowtitle") or lowered.get("title") or ""),
                    "windowSize": [width, height]
                    if isinstance(width, (int, float)) and isinstance(height, (int, float))
                    else None,
                    "resultKind": result_kind,
                    "contact": lowered.get("contact"),
                    "messages": attempt_messages if isinstance(attempt_messages, list) else [],
                    "reason": lowered.get("reason"),
                    "lineCount": len(line_list) if isinstance(line_list, list) else 0,
                }
            )
        if attempts:
            return attempts
    return []


def analyze_ocr_dump(path):
    target = pathlib.Path(path).expanduser()
    if not target.exists():
        raise StateError("OCR dump not found: " + str(target))
    try:
        raw = json.loads(target.read_text(encoding="utf-8"))
    except Exception as exc:
        raise StateError("cannot parse OCR dump " + str(target) + ": " + str(exc))

    entries = collect_entries(raw)
    window_size = extract_window_size(entries)
    observations = extract_observations(entries)
    full_text = extract_full_text(entries)
    capture_kind = extract_capture_kind(entries)
    contact_field = extract_contact_field(entries)
    message_list = extract_message_list(entries)
    attempts = extract_attempts(entries)
    chosen_chat = extract_bool(entries, ["chosenchat", "chosen_chat"])
    captured_at = find_first_scalar(entries, ["capturedat", "captured_at"])
    attempt_count = find_first_scalar(entries, ["attemptcount", "attempt_count"])

    lines = []
    if observations:
        for observation in observations:
            box = normalize_bbox(observation.get("bbox"), window_size) if observation.get("bbox") is not None else None
            lines.append(
                {
                    "text": observation["text"].strip(),
                    "confidence": observation.get("confidence"),
                    "box": box,
                }
            )
    elif full_text:
        for line in full_text.splitlines():
            if line.strip():
                lines.append({"text": line.strip(), "confidence": None, "box": None})

    all_text = "\n".join(line["text"] for line in lines)
    if full_text:
        all_text = all_text + "\n" + full_text
    found_markers = []
    for marker in ARTICLE_MARKERS:
        if marker in all_text:
            found_markers.append(marker)
    metadata_line = bool(PUBLISH_METADATA.search(all_text))

    def pane_of(line):
        box = line.get("box")
        if not box or not box.get("normalized"):
            return "unknown"
        x, y, width, height = box["box"]
        center_x = x + width / 2.0
        return "sidebar" if center_x < 0.30 else "chat"

    chat_pane_lines = 0
    sidebar_lines = 0
    header_candidates = []
    for line in lines:
        pane = pane_of(line)
        if pane == "sidebar":
            sidebar_lines += 1
        elif pane == "chat":
            chat_pane_lines += 1
        box = line.get("box")
        if box and box.get("normalized") and pane == "chat":
            x, y, width, height = box["box"]
            if y + height >= 0.86:
                header_candidates.append(line)
    header_candidates.sort(key=lambda item: item["box"]["box"][1], reverse=True)

    contact_candidate = None
    for line in header_candidates:
        candidate = line["text"].strip()
        if not contact_problems(candidate) and meaningful_count(candidate) >= 2 and len(candidate) <= 20:
            contact_candidate = candidate
            break

    derived_kind = "other"
    if len(found_markers) >= 2 or (metadata_line and len(found_markers) >= 1):
        derived_kind = "article"
    elif contact_candidate is not None and chat_pane_lines >= 2:
        derived_kind = "chatting_likely"
    elif not lines:
        derived_kind = "empty"

    findings = {
        "path": str(target),
        "fileSize": target.stat().st_size,
        "topLevelKeys": sorted(list(raw.keys())) if isinstance(raw, dict) else "list",
        "chosenChat": chosen_chat,
        "capturedAt": captured_at,
        "attemptCount": attempt_count,
        "attempts": attempts,
        "windowSize": list(window_size) if window_size else None,
        "captureKindFromDump": capture_kind,
        "derivedKind": derived_kind,
        "contactField": contact_field,
        "contactCandidates": [line["text"] for line in header_candidates[:8]],
        "contactCandidate": contact_candidate,
        "messagesField": message_list,
        "observationCount": len(observations),
        "lineCount": len(lines),
        "hasBoundingBoxes": any(line.get("box") for line in lines),
        "sidebarLines": sidebar_lines,
        "chatPaneLines": chat_pane_lines,
        "articleMarkers": found_markers,
        "publishMetadataLine": metadata_line,
        "lines": lines,
    }
    return findings


def print_ocr_analysis(findings):
    print("")
    print("=== OCR dump analysis ===")
    print("path=" + findings["path"] + " (" + str(findings["fileSize"]) + " bytes)")
    print("top_level_keys=" + repr(findings["topLevelKeys"]))
    print("window_size=" + repr(findings["windowSize"]))
    print("capture_kind_from_dump=" + repr(findings["captureKindFromDump"]))
    print("derived_kind=" + findings["derivedKind"])
    print("chosen_chat=" + repr(findings["chosenChat"]) + " attempt_count=" + repr(findings["attemptCount"]) + " captured_at=" + repr(findings["capturedAt"]))
    attempts = findings.get("attempts") or []
    if attempts:
        print("attempts:")
        for attempt_index, attempt in enumerate(attempts):
            size = attempt.get("windowSize") or ["?", "?"]
            print("  attempt[%d] window=%sx%s title=%r resultKind=%r contact=%r lines=%d reason=%r"
                  % (attempt_index, size[0], size[1], attempt.get("windowTitle"), attempt.get("resultKind"),
                     attempt.get("contact"), attempt.get("lineCount"), attempt.get("reason")))
    print("observation_count=%d line_count=%d has_bounding_boxes=%s"
          % (findings["observationCount"], findings["lineCount"], findings["hasBoundingBoxes"]))
    print("sidebar_lines=%d chat_pane_lines=%d" % (findings["sidebarLines"], findings["chatPaneLines"]))
    print("article_markers=" + repr(findings["articleMarkers"]))
    print("publish_metadata_line=" + repr(findings["publishMetadataLine"]))
    print("contact_field=" + repr(findings["contactField"]))
    print("contact_candidate=" + repr(findings["contactCandidate"]))
    print("messages_field_count=" + repr(len(findings["messagesField"]) if findings["messagesField"] is not None else None))
    print("lines (top of window first, up to 80):")
    featured = [line for line in findings["lines"] if line.get("box")]
    unpositioned = [line for line in findings["lines"] if not line.get("box")]
    if featured:
        featured.sort(key=lambda item: item["box"]["box"][1], reverse=True)
    ordered = featured + unpositioned
    for line in ordered[:80]:
        box = line.get("box")
        if box and box.get("normalized"):
            x, y, width, height = box["box"]
            pane = "sidebar" if x + width / 2.0 < 0.30 else "chat"
            header = " header=yes" if pane == "chat" and y + height >= 0.86 else ""
            confidence = line.get("confidence")
            confidence_text = "?" if confidence is None else "%.2f" % confidence
            print("  y=%.3f x=%.3f w=%.3f h=%.3f conf=%s pane=%s%s | %r"
                  % (y, x, width, height, confidence_text, pane, header, line["text"]))
        elif box and not box.get("normalized"):
            print("  bbox(unscaled)=" + repr(box.get("box")) + " | " + repr(line["text"]))
        else:
            print("  | " + repr(line["text"]))


# ---------------------------------------------------------------- main


def main(argv=None):
    parser = argparse.ArgumentParser(
        description="Decode TodayFocus WeChat capture / briefing feeds and assert the junk WeChat card is gone.",
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument("--prefs", help="replay a previously exported prefs plist instead of reading live defaults")
    parser.add_argument("--json-out", help="write decoded state (and OCR findings) as JSON to this path")
    parser.add_argument("--expect-no-junk", action="store_true", help="fail if any persisted WeChat card is junk")
    parser.add_argument("--expect-no-wechat-card", action="store_true", help="fail if any WeChat card exists")
    parser.add_argument("--expect-clean-card", action="store_true", help="fail unless one clean WeChat card exists")
    parser.add_argument("--expect-capture-clean", action="store_true", help="fail unless persisted capture is a real chat")
    parser.add_argument("--expect-capture-invalid", action="store_true", help="fail unless persisted capture is empty/junk")
    parser.add_argument("--expect-capture-empty", action="store_true", help="fail unless persisted capture is completely empty (no contact/messages)")

    parser.add_argument("--ocr-dump", nargs="?", const="auto", help="analyze an OCR dump JSON (default: tmp/wechat-ocr-dump.json)")
    parser.add_argument("--ocr-json-out", help="write OCR findings JSON to this path")
    parser.add_argument("--allow-missing-feeds", action="store_true", help="do not fail expect-no-junk when a feed key is absent")
    parser.add_argument("--expect-absent-string", action="append", default=[], help="fail if this substring appears in a decoded feed / capture text (repeatable)")
    parser.add_argument("--expect-card-count", action="append", default=[], help="fail unless feed has this many cards, e.g. morning:5 (repeatable)")
    parser.add_argument("--skip-prefs", action="store_true", help="do not read UserDefaults (OCR-dump only mode)")
    args = parser.parse_args(argv)

    payload = {"timestamp": dt.datetime.now().astimezone().isoformat(timespec="seconds")}
    failures = []
    assertion_results = {}

    if not args.skip_prefs:
        try:
            prefs, source = load_prefs(args.prefs)
        except StateError as exc:
            print("ERROR: " + str(exc), file=sys.stderr)
            return 2
        capture = analyze_capture(prefs)
        feeds = [analyze_feed(name, key, prefs) for name, key in FEED_KEYS]
        print("=== source: " + source + " ===")
        print_capture(capture)
        for feed in feeds:
            print_feed(feed)
        payload["prefsSource"] = source
        payload["capture"] = capture
        payload["feeds"] = feeds

        if args.expect_no_junk:
            scope = feeds
            if args.allow_missing_feeds:
                scope = [feed for feed in feeds if feed["decodable"]]
                if not scope:
                    failures.extend(["no decodable feed found"])
            current = check_no_junk(scope)
            assertion_results["no-junk-wechat-card"] = current
            failures.extend(current)
            assertion("no-junk-wechat-card", current)
        if args.expect_no_wechat_card:
            current = check_no_wechat_card(feeds)
            assertion_results["no-wechat-card"] = current
            failures.extend(current)
            assertion("no-wechat-card", current)
        if args.expect_clean_card:
            current = check_clean_card(feeds)
            assertion_results["clean-wechat-card"] = current
            failures.extend(current)
            assertion("clean-wechat-card", current)
        if args.expect_capture_clean:
            current = check_capture_clean(capture)
            assertion_results["capture-clean"] = current
            failures.extend(current)
            assertion("capture-clean", current)
        if args.expect_capture_invalid:
            current = check_capture_invalid(capture)
            assertion_results["capture-invalid"] = current
            failures.extend(current)
            assertion("capture-invalid", current)
        if args.expect_capture_empty:
            current = check_capture_empty(capture)
            assertion_results["capture-empty"] = current
            failures.extend(current)
            assertion("capture-empty", current)
        for needle in args.expect_absent_string:
            current = check_absent_strings(prefs, [needle])
            assertion_results["absent-string:" + needle] = current
            failures.extend(current)
            assertion("absent-string " + repr(needle), current)
        if args.expect_card_count:
            current = check_card_counts(feeds, args.expect_card_count)
            assertion_results["card-counts"] = current
            failures.extend(current)
            assertion("card-counts " + repr(args.expect_card_count), current)
    else:
        payload["prefsSource"] = None

    if args.ocr_dump is not None:
        dump_path = DEFAULT_DUMP if args.ocr_dump == "auto" else pathlib.Path(args.ocr_dump)
        try:
            findings = analyze_ocr_dump(dump_path)
        except StateError as exc:
            print("ERROR: " + str(exc), file=sys.stderr)
            return 2
        print_ocr_analysis(findings)
        payload["ocrDump"] = findings
        if args.ocr_json_out:
            ocr_target = pathlib.Path(args.ocr_json_out)
            ocr_target.parent.mkdir(parents=True, exist_ok=True)
            ocr_target.write_text(json.dumps(findings, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
            print("OCR findings JSON: " + str(ocr_target))

    payload["assertions"] = assertion_results

    if args.json_out:
        target = pathlib.Path(args.json_out)
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        print("")
        print("state JSON: " + str(target))

    if failures:
        print("")
        print("RESULT: FAIL (" + str(len(failures)) + " problem(s))")
        return 1
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except BrokenPipeError:
        sys.exit(0)
