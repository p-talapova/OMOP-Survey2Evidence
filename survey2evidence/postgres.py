"""Private demonstration cluster and noninteractive PostgreSQL transport."""
from __future__ import annotations

from contextlib import contextmanager
from pathlib import Path
import os
import re
import secrets
import shutil
import subprocess
import tempfile


def tool(name: str) -> str:
    if name not in {"pg_ctl", "initdb", "psql", "Rscript"}:
        raise ValueError("Unrecognized program")
    exe = name + (".exe" if os.name == "nt" else "")
    override = os.environ.get("SQ_RSCRIPT" if name == "Rscript" else "SQ_PG_BIN")
    if override:
        path = Path(override) if name == "Rscript" else Path(override)/exe
        if not path.is_file():
            raise FileNotFoundError(f"Missing executable {path}")
        return str(path.resolve())
    if resolved := shutil.which(exe):
        return resolved
    home = Path(os.getenv("ProgramFiles", "C:/Program Files"))
    roots = ([home / "R"] if name == "Rscript" else
             [home/"PostgreSQL", Path("/usr/lib/postgresql"), Path("/Library/PostgreSQL")])
    candidates = [p for base in roots for p in base.glob("*/bin/" + exe)]
    if not candidates:
        raise FileNotFoundError(f"Cannot find {name}. See the local setup instructions.")
    return str(max(candidates, key=lambda p: tuple(map(int,re.findall(r"\d+",p.parents[1].name)))))


def _run(args, env, cwd=None, script=None):
    # On Windows pg_ctl can leave pipe handles open in the server process.
    # Regular files avoid waiting for the server while starting the demo.
    with tempfile.TemporaryFile() as out, tempfile.TemporaryFile() as err:
        proc = subprocess.run(args, cwd=cwd, env=env,
                              input=script.encode("utf-8") if script is not None else None,
                              stdout=out, stderr=err,
                              creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
        out.seek(0)
        err.seek(0)
        if proc.returncode:
            reason = (err.read() or out.read()).decode("utf-8","replace")
            raise RuntimeError(reason.strip()[-1500:] or f"{Path(args[0]).name} failed")
        return out.read().decode("utf-8").replace("\r\n","\n")


def psql(script: str, env: dict[str,str]) -> str:
    return _run([tool("psql"), "-X", "-w", "-q", "-v", "ON_ERROR_STOP=1", "-f", "-"],
                {**env,"PGCLIENTENCODING":"UTF8"},script=script)


@contextmanager
def demo_cluster():
    """Do not inherit any PostgreSQL settings or use a running site service."""
    env = {k:v for k,v in os.environ.items() if not k.upper().startswith("PG")}
    init, ctl = tool("initdb"), tool("pg_ctl")
    tool("psql")
    root = Path(tempfile.mkdtemp(prefix="s2e-"))
    password = secrets.token_hex(32)
    key = root/"pw"
    try:
        key.write_text(password + "\n", encoding="ascii")
        _run([init, "-D","db","-U","sqdemo","--locale=C","-E","UTF8",
              "--auth=scram-sha-256","--pwfile=pw","--no-sync"],env,root)
        key.unlink()
        port = str(49152 + secrets.randbelow(14000))
        options = f"-p {port} -h 127.0.0.1 -c shared_buffers=16MB"
        if os.name != "nt":
            options += " -c unix_socket_directories="
        _run([ctl,"start","-D","db","-l","server.log","-w","-t","45","-o",options],env,root)
        yield dict(env,PGHOST="127.0.0.1",PGDATABASE="postgres",PGUSER="sqdemo",
                   PGPORT=port,PGPASSWORD=password,PGCONNECT_TIMEOUT="5")
    finally:
        key.unlink(missing_ok=True)
        pid = root/"db"/"postmaster.pid"
        if pid.exists():
            _run([ctl,"stop","-D","db","-m","fast","-w","-t","30"],env,root)
        if not pid.exists():
            shutil.rmtree(root)
