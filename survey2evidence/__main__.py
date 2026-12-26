"""Command-line interface."""
import argparse
import sys
import subprocess
from pathlib import Path
from . import __version__, run_demo, run_site, run_hades
from .response import run_example
from .postgres import tool


def main():
    ap=argparse.ArgumentParser(prog="survey2evidence",description="Build and audit OMOP survey cohorts or compare coding strategies")
    ap.add_argument("--version",action="version",version=__version__)
    sub=ap.add_subparsers(dest="mode",required=True)
    for name,description in (
        ("demo","Run synthetic cohorts in an isolated temporary PostgreSQL cluster"),
        ("check","Run the demo and deliberately exercise site errors in that private cluster"),
        ("response","Run only the 400-person response example without a database"),
        ("site","Run configured profiles on the selected PostgreSQL site")):
        parser=sub.add_parser(name,help=description)
        parser.add_argument("--output",type=Path,help="Results directory, or parent folder for site mode")
    sub.add_parser("hades",help="Run the optional R HADES adapter on prepared site tables")
    sub.add_parser("doctor",help="Show local program availability without opening a database")
    opt=sub.add_parser("optimize",help="Compare 64 synthetic survey representation policies offline")
    opt.add_argument("--output",type=Path,default=Path("results/optimizer"))
    opt.add_argument("--seed",type=int,default=41)
    opt.add_argument("--budget",type=int,default=4,choices=range(11),help="Maximum new local tokens")
    opt.add_argument("--people-per-cell",type=int,default=80,help="People per site and form version")
    a=ap.parse_args()
    try:
        if a.mode=="optimize":
            from .representation_optimizer import run_optimizer
            data=run_optimizer(a.output,seed=a.seed,budget=a.budget,people_per_cell=a.people_per_cell)
            winner=data["policies"][data["selection_id"]]
            print("Selected items:", ", ".join(winner["selected"]) or "none")
            print("New codes:",winner["new_codes"],"Development:",winner["score"]["mixed"],
                  "Held-out:",winner["valid"]["complete"]["mixed"],"Gap:",winner["valid"]["gap"]["mixed"])
            print(a.output/"Survey2Evidence_Optimizer.html")
        elif a.mode=="doctor":
            print(f"Survey2Evidence {__version__} | Python {sys.version.split()[0]}")
            for name in ("psql","pg_ctl","initdb","Rscript"):
                try:
                    print(name,tool(name))
                except FileNotFoundError:
                    print(name,"not found")
            print("Rscript is optional. This check does not inspect installed R packages.")
        elif a.mode=="hades":
            return run_hades()
        elif a.mode=="response":
            print(run_example(a.output or "results/python_response"))
        else:
            if a.mode=="site":
                result=run_site(output_root=a.output or "results/local")
            else:
                result=run_demo(a.output or "results/python_demo",check=a.mode=="check")
                print(f"Passed {result.checks} checks on synthetic data. No live CDM accessed.")
            print(f"{len(result.counts)} cohort definitions. Results in {result.directory}")
    except (OSError,RuntimeError,ValueError,subprocess.CalledProcessError) as exc:
        print(f"Survey2Evidence stopped. {exc}",file=sys.stderr)
        return 1
    return 0


if __name__=="__main__":
    sys.exit(main())
