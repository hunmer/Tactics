"""python tools/job_outfits.py [职业ID ...] — 导入已选定的职业动作图集。"""
import sys


if __name__ == "__main__":
    from import_outfits import ROOT, import_jobs, read, update_media
    jobs = sys.argv[1:]
    available = read(ROOT / "docs/outfit_catalog/hero338/manifest.json")["roles"]
    if set(jobs) - {role["id"] for role in available}:
        raise SystemExit("未知职业 ID")
    import_jobs(read(ROOT / "game/data/outfit_frames.json")["actions"], jobs)
    update_media()
