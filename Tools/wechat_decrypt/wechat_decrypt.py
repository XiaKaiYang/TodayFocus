#!/usr/bin/env python3
"""
WeChat macOS message_0.db SQLCipher 4 Decryptor & Key Validator
Compatible with WeChat 4.x / Universal PC-Mac (xwechat_mac)
"""

import sys
import os
import argparse
import hashlib
import glob
from pathlib import Path
from cryptography.hazmat.primitives.ciphers import Cipher, algorithms, modes
from cryptography.hazmat.backends import default_backend

SQLITE_HEADER = b"SQLite format 3\x00"
DEFAULT_PAGESIZE = 4096
DEFAULT_ITER = 64000
RESERVE_SIZE = 48
SALT_SIZE = 16
IV_SIZE = 16

def find_wechat_db():
    base = Path.home() / "Library/Containers/com.tencent.xinWeChat/Data/Documents/xwechat_files"
    if not base.exists():
        return None, None
    users = [p for p in base.iterdir() if p.is_dir() and (p.name.startswith("wxid_") or (len(p.name) > 10 and p.name not in ("all_users", "Backup")))]
    if not users:
        return None, None
    user_dir = users[0]
    db_path = user_dir / "db_storage/message/message_0.db"
    return user_dir.name, db_path if db_path.exists() else None

def test_key(db_path, raw_key_hex):
    try:
        raw_key = bytes.fromhex(raw_key_hex.strip())
        if len(raw_key) != 32:
            return False, f"Key 长度应为 32 字节 (64 个十六进制字符)，当前为 {len(raw_key)} 字节"
    except ValueError as e:
        return False, f"无效的十六进制字符串: {e}"

    with open(db_path, "rb") as f:
        page1 = f.read(DEFAULT_PAGESIZE)
        if len(page1) < DEFAULT_PAGESIZE:
            return False, "数据库文件尺寸异常，无法读取第一页"

    salt = page1[:SALT_SIZE]
    iv = page1[DEFAULT_PAGESIZE - RESERVE_SIZE : DEFAULT_PAGESIZE - RESERVE_SIZE + IV_SIZE]
    cipher_bytes = page1[SALT_SIZE : DEFAULT_PAGESIZE - RESERVE_SIZE]

    enc_key = hashlib.pbkdf2_hmac("sha1", raw_key, salt, DEFAULT_ITER, dklen=32)

    cipher = Cipher(algorithms.AES(enc_key), modes.CBC(iv), backend=default_backend())
    decryptor = cipher.decryptor()
    decrypted = decryptor.update(cipher_bytes) + decryptor.finalize()

    if decrypted.startswith(SQLITE_HEADER[:14]):
        return True, "Key 验证成功！能够正确解密 SQLite 文件头 (SQLite format 3)"
    else:
        return False, "解密失败：解密后内容未包含有效的 SQLite 文件头，Key 不正确"

def decrypt_database(db_path, raw_key_hex, output_path):
    valid, msg = test_key(db_path, raw_key_hex)
    if not valid:
        print(f"❌ {msg}")
        return False

    raw_key = bytes.fromhex(raw_key_hex.strip())
    with open(db_path, "rb") as fin, open(output_path, "wb") as fout:
        # Page 1
        page1 = fin.read(DEFAULT_PAGESIZE)
        salt = page1[:SALT_SIZE]
        iv = page1[DEFAULT_PAGESIZE - RESERVE_SIZE : DEFAULT_PAGESIZE - RESERVE_SIZE + IV_SIZE]
        cipher_bytes = page1[SALT_SIZE : DEFAULT_PAGESIZE - RESERVE_SIZE]

        enc_key = hashlib.pbkdf2_hmac("sha1", raw_key, salt, DEFAULT_ITER, dklen=32)

        cipher = Cipher(algorithms.AES(enc_key), modes.CBC(iv), backend=default_backend())
        decryptor = cipher.decryptor()
        decrypted_p1 = decryptor.update(cipher_bytes) + decryptor.finalize()

        # Write Page 1: SQLITE_HEADER (16) + decrypted payload (4032) + 48 padding
        fout.write(SQLITE_HEADER)
        fout.write(decrypted_p1[len(SQLITE_HEADER):])
        fout.write(b"\x00" * RESERVE_SIZE)

        page_num = 2
        while True:
            page = fin.read(DEFAULT_PAGESIZE)
            if not page:
                break
            if len(page) < DEFAULT_PAGESIZE:
                break

            iv = page[DEFAULT_PAGESIZE - RESERVE_SIZE : DEFAULT_PAGESIZE - RESERVE_SIZE + IV_SIZE]
            cipher_bytes = page[: DEFAULT_PAGESIZE - RESERVE_SIZE]

            cipher = Cipher(algorithms.AES(enc_key), modes.CBC(iv), backend=default_backend())
            decryptor = cipher.decryptor()
            dec_page = decryptor.update(cipher_bytes) + decryptor.finalize()

            fout.write(dec_page)
            fout.write(b"\x00" * RESERVE_SIZE)
            page_num += 1

    print(f"✅ 解密完成！共解密 {page_num - 1} 页，产出明文 SQLite: {output_path}")
    return True

def scan_memory_for_candidate_keys(pid, db_path):
    """
    通过读取微信进程内存（需要 sudo 权限）搜索 candidate key
    """
    print(f"🔍 正在尝试扫描微信进程 (PID: {pid}) 内存查找候选解密密钥...")
    # 在非 root 下给出指引
    if os.geteuid() != 0:
        print("⚠️ 提示: macOS 读写其他进程内存受 SIP 与 Hardened Runtime 保护，需要使用 `sudo python3 wechat_decrypt.py --scan` 运行。")
        return None
    return None

def main():
    parser = argparse.ArgumentParser(description="TodayFocus 微信本地 SQLCipher 数据库解密工具")
    parser.add_argument("--key", help="64位十六进制 Raw Key")
    parser.add_argument("--db", help="微信 message_0.db 路径 (默认自动探测)")
    parser.add_argument("--out", help="解密后 SQLite 输出路径 (默认当前目录下 message_decrypted.sqlite)")
    parser.add_argument("--test", action="store_true", help="仅验证 Key 是否正确，不导出完整库")
    parser.add_argument("--scan", action="store_true", help="探测本地环境与微信进程")
    args = parser.parse_args()

    user, detected_db = find_wechat_db()
    db_path = args.db or (str(detected_db) if detected_db else None)

    print("=" * 60)
    print("TodayFocus 微信聊天记录离线解密与环境分析工具 (macOS)")
    print("=" * 60)
    if user:
        print(f"👤 检测到当前微信账号: {user}")
    if db_path:
        size_mb = os.path.getsize(db_path) / (1024 * 1024)
        print(f"📁 目标消息库: {db_path} ({size_mb:.2f} MB)")
    else:
        print("❌ 未能自动探测到微信 message_0.db，请使用 --db 指定路径")
        return

    if args.key:
        if args.test:
            ok, msg = test_key(db_path, args.key)
            print("结果:", msg)
        else:
            out_file = args.out or str(Path.home() / "Documents/TodayFocus/message_decrypted.sqlite")
            decrypt_database(db_path, args.key, out_file)
    else:
        print("\n💡 使用方法:")
        print("1. 验证 Key:  python3 Tools/wechat_decrypt/wechat_decrypt.py --key <64位Hex密钥> --test")
        print("2. 导出明文库: python3 Tools/wechat_decrypt/wechat_decrypt.py --key <64位Hex密钥> --out decrypted.sqlite")
        print("3. 若尚未获取 Key，推荐使用 TodayFocus 界面中的【辅助功能无障碍监听】（免密、零侵入、实时提取待办与群聊）")

if __name__ == "__main__":
    main()
