#!/usr/bin/env python3
"""build_models.py — ИЗМЕНЕНО 27.12.2026. ОДНА КОМАНДА собирает все 3D-модели из листов ChatGPT.

    python3 tools/build_models.py                 # всё, что изменилось (новые/обновлённые листы)
    python3 tools/build_models.py --force         # пересобрать всё
    python3 tools/build_models.py --only "zombie_*"   # только зомби
    python3 tools/build_models.py --list          # показать план, ничего не собирать

Как работает:
  1) recipes.find_jobs — список задач по правилам (какой лист → какая модель);
  2) пропускаем задачи, где модель НОВЕЕ листа (как make: не делаем работу дважды);
  3) остальное — параллельно на всех ядрах процессора (ProcessPoolExecutor: каждая модель в своём процессе).
"""
import argparse, os, sys, time
from concurrent.futures import ProcessPoolExecutor, as_completed
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from modelkit import find_jobs

PROJECT = Path(__file__).resolve().parent.parent
DEFAULT_INBOX = Path(os.environ.get("INBOX", "/mnt/user-data/uploads/Android Game/chatgpt/inbox"))


def is_fresh(job) -> bool:
    """Модель есть и новее листа (и полосы шагов) — собирать заново не нужно."""
    if not job.output.exists():
        return False
    srcs = [job.source] + ([job.options["walk"]] if job.options.get("walk") else [])
    return job.output.stat().st_mtime >= max(p.stat().st_mtime for p in srcs)


def _run(job):
    return job.run()


def main() -> int:
    ap = argparse.ArgumentParser(description="Собрать 3D-модели из листов ChatGPT")
    ap.add_argument("--inbox", type=Path, default=DEFAULT_INBOX)
    ap.add_argument("--only", default="*", help="шаблон имени модели или листа, например zombie_*")
    ap.add_argument("--force", action="store_true", help="пересобрать даже свежие")
    ap.add_argument("--list", action="store_true", help="только показать план")
    ap.add_argument("--jobs", type=int, default=os.cpu_count() or 2)
    a = ap.parse_args()

    jobs = find_jobs(a.inbox, PROJECT, a.only)
    todo = [j for j in jobs if a.force or not is_fresh(j)]
    print(f"Листов по правилам: {len(jobs)}, собрать: {len(todo)}")
    if a.list:
        for j in todo:
            print(f"  {j.source.name:34s} → {j.output.relative_to(PROJECT)}  [{j.builder.__name__}, {j.tris}]")
        return 0
    t0, failed = time.time(), 0
    with ProcessPoolExecutor(max_workers=a.jobs) as pool:
        futures = {pool.submit(_run, j): j for j in todo}
        for fut in as_completed(futures):
            try:
                print("  ok  ", fut.result())
            except Exception as e:               # одна плохая картинка не должна ронять всю сборку
                failed += 1
                print("  FAIL", futures[fut].source.name, "—", e)
    print(f"Готово за {time.time() - t0:.0f} с, ошибок: {failed}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
