"""One SQL implementation for the Python interface and optional HADES adapter."""
from __future__ import annotations

from contextlib import suppress
from dataclasses import dataclass, asdict
from datetime import datetime, timezone
from hashlib import sha256
from pathlib import Path
import csv
import io
import json
import os
import platform
import re
import subprocess

from .postgres import demo_cluster, psql, tool
from .response import run_example

BASE = Path(__file__).resolve().parent / "study"
PROFILES = ("asthma","t1dx","phq9","items")
OUTPUTS = ("metrics","counts","audit","expected","t1dx_check","items",
           "agreement","event_flow","completion")
SCRIPTS = ("01_input","02_rules","03_scores","04_output","05_events","06_items")
FIXTURES = ("sql/contract.sql","tests/fixture.sql","tests/event_fixture.sql","tests/items_fixture.sql")
VERSION = "0.3.0a2"


def _identifier(value, max_length=63):
    if (not isinstance(value,str) or not re.fullmatch("[a-z_][a-z0-9_]*",value)
            or value.startswith("pg_") or len(value)>max_length):
        raise ValueError("Expected an unquoted lower-case PostgreSQL schema name")
    return value


def _parse(text):
    return list(csv.DictReader(io.StringIO(text, newline="")))


@dataclass(frozen=True)
class Protocol:
    baseline_start: int
    baseline_end: int
    follow_start: int
    follow_target: int
    follow_end: int
    score_threshold: int
    allow_off_domain_score: bool = False

    def __post_init__(self):
        days = [self.baseline_start, self.baseline_end, self.follow_start,
                self.follow_target, self.follow_end, self.score_threshold]
        if not (all(type(n) is int and abs(n)<10000 for n in days) and
                days[0] <= days[1] < 0 < days[2] <= days[3] <= days[4] and
                0 <= days[5] <= 27 and type(self.allow_off_domain_score) is bool):
            raise ValueError("Invalid baseline, follow-up, threshold or exception flag")

    @classmethod
    def default(cls):
        row, = _parse((BASE/"config/protocol.csv").read_text(encoding="utf8"))
        return cls(*(int(row[k]) for k in ("baselineStart","baselineEnd","followStart",
                     "followTarget","followEnd","scoreThreshold")),
                   {"TRUE":True,"FALSE":False}[row["allowOffDomainScore"]])


@dataclass(frozen=True)
class Study:
    cdm: str
    inputs: str
    output: str
    vocabulary: str
    profiles: tuple[str, ...]
    clinical: bool = False

    def __post_init__(self):
        for value in (self.cdm,self.inputs,self.vocabulary):
            _identifier(value)
        _identifier(self.output,57)
        if self.output in {self.cdm,self.inputs,self.vocabulary}:
            raise ValueError("A new study schema is required")
        # Keep the validated profile list stable through SQL rendering and export.
        object.__setattr__(self, "profiles", tuple(self.profiles))
        if (not self.profiles or set(self.profiles)-set(PROFILES)
                or len(set(self.profiles))!=len(self.profiles)):
            raise ValueError(f"Select unique profiles from {PROFILES}")
        if type(self.clinical) is not bool or (self.clinical and "asthma" not in self.profiles):
            raise ValueError("Clinical comparison requires asthma")

    @classmethod
    def from_env(cls):
        e = os.environ
        cdm=e.get("SQ_CDM_SCHEMA","")
        enabled=e.get("SQ_CLINICAL","no")
        if enabled not in {"yes","no"}:
            raise ValueError("SQ_CLINICAL must be yes or no")
        return cls(cdm,e.get("SQ_INPUT_SCHEMA",""),e.get("SQ_STUDY_SCHEMA",""),
                   e.get("SQ_VOCAB_SCHEMA",cdm),
                   tuple(x.strip() for x in e.get("SQ_PROFILES","").split(",")),
                   enabled == "yes")

    def cohort_ids(self):
        defs=_parse((BASE/"config/cohorts.csv").read_text(encoding="utf8"))
        ids=[int(d["cohortId"]) for d in defs if d["profile"] in self.profiles
             and (self.clinical or not 103<=int(d["cohortId"])<=108)]
        if not ids or len(ids)!=len(set(ids)) or min(ids)<1:
            raise ValueError("Invalid cohort registry")
        return ids


@dataclass(frozen=True)
class Result:
    directory: Path
    metrics: list[dict]
    counts: list[dict]
    checks: int


def _render(path, replacements):
    sql = (BASE/path).read_text(encoding="utf-8")
    return re.sub(r"__([a-z0-9_]+?)__",lambda m:str(replacements[m[1]]),sql)


def cohort_sql(schema, cohort_id):
    """OHDSI template. Its two @parameters are bound by CohortGenerator."""
    if type(cohort_id) is not int or not 0 < cohort_id < 2**31:
        raise ValueError("Invalid cohort ID")
    return _render("sql/cohort_insert.sql", {"out":_identifier(schema),"cohort_id":cohort_id})


def _plan(spec,cfg,demo=False):
    ids=spec.cohort_ids()
    variables = {"cdm":spec.cdm,"in":spec.inputs,"out":spec.output,"voc":spec.vocabulary,
        "profiles":",".join("'"+p+"'" for p in spec.profiles),
        "ids":",".join(map(str,ids)),"allow":str(cfg.allow_off_domain_score).lower(),
        "b0":cfg.baseline_start,"b1":cfg.baseline_end,"f0":cfg.follow_start,
        "ft":cfg.follow_target,"f1":cfg.follow_end,"threshold":cfg.score_threshold}
    variables["clinical"] = _render("sql/clinical.sql",variables) if spec.clinical else ""
    parts=["BEGIN ISOLATION LEVEL REPEATABLE READ;", "SET LOCAL search_path=pg_catalog,pg_temp;"]
    if demo:
        if spec != _synthetic():
            raise ValueError("Only synthetic schemas allowed in a demo")
        parts.extend(["CREATE SCHEMA synthetic; CREATE SCHEMA intake;",
                     *(_render(f,variables) for f in FIXTURES)])
    parts.append(f"CREATE SCHEMA {spec.output};")
    parts.extend(_render(f"sql/{s}.sql",variables) for s in SCRIPTS)
    if demo:
        parts.append("CREATE TABLE pilot.portable_cohort (LIKE pilot.sq_candidates);")
        parts.extend(cohort_sql(spec.output,i).replace("@cohort_database_schema.@cohort_table",
                     "pilot.portable_cohort") for i in ids)
        parts.append(_render("tests/assertions.sql",variables))
    return "\n".join(parts)


def _synthetic():
    return Study("synthetic","intake","pilot","synthetic",PROFILES,True)


def _execute(spec,cfg,env,demo=False):
    plan=_plan(spec,cfg,demo)
    # Order each aggregate by its full grouping key, including repeatable
    # categories within an instrument. Three columns alone leave tied rows.
    keys={"items":13,"completion":5}
    queries={}
    for name in OUTPUTS:
        order=",".join(str(i) for i in range(1,keys.get(name,3)+1))
        queries[name]=f"SELECT * FROM {spec.output}.sq_{name} ORDER BY {order}"
    if demo:
        queries.update(tests="SELECT * FROM pilot.sq_tests ORDER BY 1",
                       synthetic_cohort="SELECT * FROM pilot.sq_candidates ORDER BY 1,2,3,4")
    queries["engine"]="SELECT current_setting('server_version') AS postgresql"
    emit = [f"\\echo @@{name}\nCOPY ({q}) TO STDOUT WITH (FORMAT CSV,HEADER);" for name,q in queries.items()]
    output=psql("\n".join([plan,*emit,"COMMIT;"]),env)
    blocks = re.split(r"(?m)^@@([a-z0-9_]+)\n",output)
    if blocks[1::2]!=list(queries):
        raise RuntimeError("Unexpected output from PostgreSQL")
    return dict(zip(blocks[1::2],blocks[2::2])),sha256(plan.encode()).hexdigest()


def _write(folder, spec, cfg, tables, fingerprint, mode, extra=None):
    folder=Path(folder)
    if mode!="site":
        folder.mkdir(parents=True, exist_ok=True)
    for name,data in tables.items():
        (folder/(name+".csv")).write_text(data,encoding="utf8",newline="")
    manifest=dict(package="survey2evidence",version=VERSION,mode=mode,
        utc=datetime.now(timezone.utc).isoformat(),python=platform.python_version(),
        postgresql=_parse(tables["engine"])[0]["postgresql"],
        profiles=list(spec.profiles),clinical=spec.clinical,ids=spec.cohort_ids(),
        protocol=asdict(cfg),sql_sha256=fingerprint,
        clinical_validation=False,hades_executed=False)
    if extra:
        manifest.update(extra)
    (folder/"manifest.json").write_text(json.dumps(manifest,indent=2)+"\n",encoding="utf8")
    return Result(folder,_parse(tables["metrics"]),_parse(tables["counts"]),
        sum(len(_parse(tables[k])) for k in ("tests","site_checks") if k in tables))


def _site_env():
    env = dict(os.environ)
    unset=[k for k in ("PGHOST","PGUSER","PGDATABASE") if not env.get(k)]
    if unset:
        raise ValueError("Set explicit PostgreSQL settings: "+", ".join(unset))
    return env


def run_site(spec=None, protocol=None, output_root="results/local"):
    """One private, isolated site schema. No patient rows leave PostgreSQL."""
    spec=spec or Study.from_env()
    cfg=protocol or Protocol.default()
    folder=Path(output_root)/spec.output
    env=_site_env()
    # Reserve a new, private directory before PostgreSQL can commit the study.
    # Concurrent runs must not publish into each other's result folders.
    try:
        folder.mkdir(mode=0o700, parents=True)
    except FileExistsError as exc:
        raise FileExistsError("Use an unused site results folder and schema") from exc
    try:
        tables, fingerprint=_execute(spec,cfg,env)
    except Exception:
        with suppress(OSError):
            folder.rmdir()  # Only remove the empty directory we reserved.
        raise
    return _write(folder,spec,cfg,tables,fingerprint,"site")


def run_hades():
    """Explicit optional hand-off. Requires a completed site run and an R environment."""
    spec=Study.from_env()
    env=_site_env()
    if not all(env.get(k) for k in ("PGPASSWORD","DATABASECONNECTOR_JAR_FOLDER")):
        raise ValueError("Set the HADES connection variables described in docs/HADES.md")
    completed=subprocess.run([tool("Rscript"),"run.R","hades"],cwd=BASE,env=env,check=True)
    return completed.returncode


def run_demo(output_dir="results/python_demo", *, check=False):
    """Run only against a new disposable PostgreSQL database, irrespective of site settings."""
    from dataclasses import replace
    spec=_synthetic()
    cfg=replace(Protocol.default(),allow_off_domain_score=True)
    with demo_cluster() as env:
        tables, fingerprint=_execute(spec,cfg,env,demo=True)
        if check:
            from .validation import site_checks
            tables["site_checks"]=site_checks(env)
    checks=_parse(tables["tests"])
    if not checks or not all(r["passed"]=="t" for r in checks):
        raise RuntimeError("Synthetic assertions did not all pass")
    result=_write(output_dir,spec,cfg,tables,fingerprint,"check" if check else "demo")
    run_example(result.directory)
    return result
