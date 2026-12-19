#!/usr/bin/env python3
"""Update a DST Steam Workshop item via Don't Starve Together's steam_api64.dll.

Updates only:
  - contentfolder (optional, skipped with --tag-only)
  - changenote (optional, UTF-8 with real newlines)
  - tags (fetches existing tags and replaces/appends version:<X.Y.Z>)
  - update language (default: english)

Never touches title, description, previewfile, or visibility.
Requires the Steam desktop client to be running and logged in.
"""

from __future__ import annotations

import argparse
import ctypes
import json
import os
import re
import sys
import time
import urllib.parse
import urllib.request
from pathlib import Path

DST_APP_ID = 322330
SUBMIT_ITEM_UPDATE_CALLBACK_ID = 3404
GET_DETAILS_URL = "https://api.steampowered.com/ISteamRemoteStorage/GetPublishedFileDetails/v1/"


class SteamParamStringArray_t(ctypes.Structure):
    _fields_ = [
        ("m_ppStrings", ctypes.POINTER(ctypes.c_char_p)),
        ("m_nNumStrings", ctypes.c_int32),
    ]


class SubmitItemUpdateResult_t(ctypes.Structure):
    _pack_ = 8
    _fields_ = [
        ("m_eResult", ctypes.c_int32),
        ("m_bUserNeedsToAcceptWorkshopLegalAgreement", ctypes.c_bool),
        ("m_nPublishedFileId", ctypes.c_uint64),
    ]


def fetch_existing_tags(item_id: int) -> list[str]:
    payload = urllib.parse.urlencode(
        {"itemcount": 1, "publishedfileids[0]": str(item_id)}
    ).encode("utf-8")
    req = urllib.request.Request(GET_DETAILS_URL, data=payload)
    with urllib.request.urlopen(req, timeout=15) as resp:
        data = json.loads(resp.read().decode("utf-8"))
    details = data["response"]["publishedfiledetails"][0]
    tags = [entry["tag"] for entry in details.get("tags", []) if entry.get("tag")]
    if not tags:
        raise RuntimeError(
            f"GetPublishedFileDetails returned no tags for {item_id}; refusing to overwrite."
        )
    return tags


def compute_updated_tags(existing_tags: list[str], version: str) -> list[str]:
    target_tag = f"version:{version}"
    updated: list[str] = []
    replaced = False
    for tag in existing_tags:
        if tag.startswith("version:"):
            updated.append(target_tag)
            replaced = True
        else:
            updated.append(tag)
    if not replaced:
        updated.append(target_tag)
    return updated


def load_steam_api(dll_path: str):
    if not os.path.isfile(dll_path):
        raise FileNotFoundError(f"steam_api64.dll not found: {dll_path}")
    api = ctypes.CDLL(dll_path)
    api.SteamAPI_Init.restype = ctypes.c_bool
    api.SteamAPI_Shutdown.restype = None
    api.SteamAPI_RunCallbacks.restype = None
    api.SteamAPI_SteamUGC_v015.restype = ctypes.c_void_p
    api.SteamAPI_SteamUtils_v010.restype = ctypes.c_void_p

    api.SteamAPI_ISteamUGC_StartItemUpdate.argtypes = [ctypes.c_void_p, ctypes.c_uint32, ctypes.c_uint64]
    api.SteamAPI_ISteamUGC_StartItemUpdate.restype = ctypes.c_uint64

    api.SteamAPI_ISteamUGC_SetItemUpdateLanguage.argtypes = [ctypes.c_void_p, ctypes.c_uint64, ctypes.c_char_p]
    api.SteamAPI_ISteamUGC_SetItemUpdateLanguage.restype = ctypes.c_bool

    api.SteamAPI_ISteamUGC_SetItemTags.argtypes = [ctypes.c_void_p, ctypes.c_uint64, ctypes.POINTER(SteamParamStringArray_t)]
    api.SteamAPI_ISteamUGC_SetItemTags.restype = ctypes.c_bool

    api.SteamAPI_ISteamUGC_SetItemContent.argtypes = [ctypes.c_void_p, ctypes.c_uint64, ctypes.c_char_p]
    api.SteamAPI_ISteamUGC_SetItemContent.restype = ctypes.c_bool

    api.SteamAPI_ISteamUGC_SubmitItemUpdate.argtypes = [ctypes.c_void_p, ctypes.c_uint64, ctypes.c_char_p]
    api.SteamAPI_ISteamUGC_SubmitItemUpdate.restype = ctypes.c_uint64

    api.SteamAPI_ISteamUGC_GetItemUpdateProgress.argtypes = [
        ctypes.c_void_p,
        ctypes.c_uint64,
        ctypes.POINTER(ctypes.c_uint64),
        ctypes.POINTER(ctypes.c_uint64),
    ]
    api.SteamAPI_ISteamUGC_GetItemUpdateProgress.restype = ctypes.c_int32

    api.SteamAPI_ISteamUtils_IsAPICallCompleted.argtypes = [
        ctypes.c_void_p,
        ctypes.c_uint64,
        ctypes.POINTER(ctypes.c_bool),
    ]
    api.SteamAPI_ISteamUtils_IsAPICallCompleted.restype = ctypes.c_bool

    api.SteamAPI_ISteamUtils_GetAPICallResult.argtypes = [
        ctypes.c_void_p,
        ctypes.c_uint64,
        ctypes.c_void_p,
        ctypes.c_int32,
        ctypes.c_int32,
        ctypes.POINTER(ctypes.c_bool),
    ]
    api.SteamAPI_ISteamUtils_GetAPICallResult.restype = ctypes.c_bool
    return api


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--steam-api-dll", required=True)
    parser.add_argument("--item-id", type=int, required=True)
    parser.add_argument("--version", required=True)
    parser.add_argument("--content-folder")
    parser.add_argument("--changenote-file")
    parser.add_argument("--language", default="english")
    parser.add_argument("--tag-only", action="store_true")
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument("--timeout", type=int, default=300)
    args = parser.parse_args()

    existing_tags = fetch_existing_tags(args.item_id)
    new_tags = compute_updated_tags(existing_tags, args.version)

    change_note: str | None = None
    if args.changenote_file and not args.tag_only:
        change_note = Path(args.changenote_file).read_text(encoding="utf-8").replace("\r\n", "\n").strip()

    content_folder: str | None = None
    if not args.tag_only:
        if not args.content_folder or not os.path.isdir(args.content_folder):
            raise FileNotFoundError(f"Content folder not found: {args.content_folder}")
        content_folder = os.path.abspath(args.content_folder)

    print(f"Item ID: {args.item_id}")
    print(f"Language: {args.language}")
    print(f"Tags: {existing_tags} -> {new_tags}")
    if content_folder:
        print(f"Content folder: {content_folder}")
    if change_note is not None:
        print(f"Change note:\n{change_note}")

    if args.dry_run:
        print("[DRY RUN] Skipping SteamAPI submission.")
        return 0

    os.environ["SteamAppId"] = str(DST_APP_ID)
    os.environ["SteamGameId"] = str(DST_APP_ID)

    api = load_steam_api(args.steam_api_dll)
    if not api.SteamAPI_Init():
        raise RuntimeError(
            "SteamAPI_Init failed. Ensure the Steam desktop client is running and logged in."
        )

    try:
        ugc = api.SteamAPI_SteamUGC_v015()
        utils = api.SteamAPI_SteamUtils_v010()
        if not ugc or not utils:
            raise RuntimeError("Failed to obtain SteamUGC / SteamUtils interface.")

        handle = api.SteamAPI_ISteamUGC_StartItemUpdate(ugc, DST_APP_ID, args.item_id)
        if not handle:
            raise RuntimeError("StartItemUpdate returned invalid handle.")

        if not api.SteamAPI_ISteamUGC_SetItemUpdateLanguage(ugc, handle, args.language.encode("utf-8")):
            raise RuntimeError(f"SetItemUpdateLanguage({args.language}) failed.")

        c_tags = (ctypes.c_char_p * len(new_tags))(*[t.encode("utf-8") for t in new_tags])
        tag_array = SteamParamStringArray_t(m_ppStrings=c_tags, m_nNumStrings=len(new_tags))
        if not api.SteamAPI_ISteamUGC_SetItemTags(ugc, handle, ctypes.byref(tag_array)):
            raise RuntimeError("SetItemTags failed.")

        if content_folder is not None:
            if not api.SteamAPI_ISteamUGC_SetItemContent(ugc, handle, content_folder.encode("utf-8")):
                raise RuntimeError(f"SetItemContent({content_folder}) failed.")

        note_bytes = change_note.encode("utf-8") if change_note is not None else None
        call = api.SteamAPI_ISteamUGC_SubmitItemUpdate(ugc, handle, note_bytes)
        if not call:
            raise RuntimeError("SubmitItemUpdate returned invalid call handle.")

        failed = ctypes.c_bool(False)
        deadline = time.monotonic() + args.timeout
        last_status = -1
        completed = False
        while time.monotonic() < deadline:
            api.SteamAPI_RunCallbacks()
            if api.SteamAPI_ISteamUtils_IsAPICallCompleted(utils, call, ctypes.byref(failed)):
                completed = True
                break
            bp = ctypes.c_uint64(0)
            bt = ctypes.c_uint64(0)
            status = api.SteamAPI_ISteamUGC_GetItemUpdateProgress(
                ugc, handle, ctypes.byref(bp), ctypes.byref(bt)
            )
            if status != last_status:
                print(f"Progress status={status} bytes={bp.value}/{bt.value}", flush=True)
                last_status = status
            time.sleep(0.25)

        if not completed:
            raise TimeoutError(f"Timed out after {args.timeout}s waiting for SubmitItemUpdate.")

        result = SubmitItemUpdateResult_t()
        ok = api.SteamAPI_ISteamUtils_GetAPICallResult(
            utils,
            call,
            ctypes.byref(result),
            ctypes.sizeof(result),
            SUBMIT_ITEM_UPDATE_CALLBACK_ID,
            ctypes.byref(failed),
        )
        if not ok or failed.value or result.m_eResult != 1:
            raise RuntimeError(
                f"SubmitItemUpdate failed: ok={ok} failed={failed.value} eResult={result.m_eResult}"
            )
        if result.m_bUserNeedsToAcceptWorkshopLegalAgreement:
            print("WARNING: Steam requires accepting the Workshop Legal Agreement on the web page.")
        print(f"SUCCESS: Published file {result.m_nPublishedFileId} updated.")
        return 0
    finally:
        api.SteamAPI_Shutdown()


if __name__ == "__main__":
    raise SystemExit(main())