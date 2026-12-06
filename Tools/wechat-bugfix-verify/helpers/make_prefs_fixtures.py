#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Generate synthetic prefs plists used to selftest dump_state.py assertion modes.

Writes two plists into evidence/selftest/:
  prefs-clean-synthetic.plist  valid chat capture + one clean WeChat card in both feeds
  prefs-junk-synthetic.plist   the original junk signature (contact •、>C + article fragments)

Usage: make_prefs_fixtures.py [--out-dir DIR]
These fixtures contain no real user data.
"""

from __future__ import annotations

import argparse
import json
import pathlib
import plistlib
import uuid

CONTACT_KEY = "TodayFocus.WeChat.LastCapturedContact"
MESSAGES_KEY = "TodayFocus.WeChat.RecentCapturedMessages"
MORNING_KEY = "todayfocus.ai_workspace_briefing_feed_json"
EVENING_KEY = "todayfocus.ai_workspace_evening_feed_json"
TIMESTAMP = 815387523.895


def new_id():
    return str(uuid.uuid4()).upper()


def message(text, chat_title):
    return {"id": new_id(), "chatTitle": chat_title, "text": text, "timestamp": TIMESTAMP}


def wechat_card(contact, item_titles):
    return {
        "id": new_id(),
        "kind": "checklist",
        "categoryBadge": "微信待办 · 事务推进",
        "categoryIcon": "bubble.left.and.text.bubble.right.fill",
        "categoryThemeColor": "amber",
        "title": "与「" + contact + "」的关键约定与事务待办",
        "actionButtonText": "打开微信跟进",
        "actionType": "open_wechat",
        "checklistItems": [
            {
                "id": new_id(),
                "title": title,
                "tag": "待跟进",
                "tagColor": "amber",
                "description": "来自与「" + contact + "」的会话沟通要点，建议及时确认与推进。",
                "isDone": False,
            }
            for title in item_titles
        ],
    }


def other_card():
    return {
        "id": new_id(),
        "kind": "checklist",
        "categoryBadge": "备考与错题 · Anki",
        "categoryIcon": "brain.head.profile",
        "categoryThemeColor": "purple",
        "title": "Anki 今日复习",
        "checklistItems": [
            {"id": new_id(), "title": "资料分析 10 题", "tag": "复习", "tagColor": "purple", "isDone": False}
        ],
    }


def feed(wechat_card_or_none):
    cards = [other_card()]
    if wechat_card_or_none is not None:
        cards.insert(1, wechat_card_or_none)
    return {"generatedAt": TIMESTAMP, "cards": cards}


def encode(value):
    return json.dumps(value, ensure_ascii=False).encode("utf-8")


def clean_prefs():
    contact = "张三"
    messages = [
        message("明天下午三点一起去图书馆吧", contact),
        message("记得带上那本《数据结构》教材", contact),
    ]
    card = wechat_card(contact, ["明天下午三点一起去图书馆吧", "记得带上那本《数据结构》教材"])
    return {
        CONTACT_KEY: contact,
        MESSAGES_KEY: encode(messages),
        MORNING_KEY: encode(feed(card)),
        EVENING_KEY: encode(feed(card)),
        "TodayFocus.WeChat.MonitoringEnabled": True,
    }


def junk_prefs():
    contact = "•、>C"
    junk_texts = [
        "太，男子失去大部分记忆，甚至…⑧ Q",
        "•问AI",
        "民…",
        "男子失去大部分记忆，甚至叫不出孩子名字，半夜却总独自到校门口",
    ]
    messages = [message(text, contact) for text in junk_texts]
    card = wechat_card(contact, junk_texts[:4])
    return {
        CONTACT_KEY: contact,
        MESSAGES_KEY: encode(messages),
        MORNING_KEY: encode(feed(card)),
        EVENING_KEY: encode(feed(card)),
        "TodayFocus.WeChat.MonitoringEnabled": True,
    }


def main():
    parser = argparse.ArgumentParser(description="Generate synthetic prefs fixtures for dump_state.py selftests")
    parser.add_argument("--out-dir", default=None)
    args = parser.parse_args()
    script_dir = pathlib.Path(__file__).resolve().parent
    out_dir = pathlib.Path(args.out_dir) if args.out_dir else script_dir.parent / "evidence" / "selftest"
    out_dir.mkdir(parents=True, exist_ok=True)
    targets = [
        ("prefs-clean-synthetic.plist", clean_prefs()),
        ("prefs-junk-synthetic.plist", junk_prefs()),
    ]
    for name, payload in targets:
        path = out_dir / name
        with path.open("wb") as handle:
            plistlib.dump(payload, handle)
        path.chmod(0o600)
        print(str(path))


if __name__ == "__main__":
    main()
