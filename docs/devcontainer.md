# Dev Container

A ready VS Code setup for editing, linting and running the SAS code. It follows the one in
[`sas-modernization-lab`](https://github.com/sahithisarvepalli/sas-modernization-lab).

## Start It

You need Docker and the VS Code **Dev Containers** extension.

1. Clone the repo and open it in VS Code.
2. Choose **Reopen in Container**. The first start takes a few minutes.
3. When setup has finished, open a new terminal (**Terminal > New Terminal**) and answer the SAS
   OnDemand login questions.

## What Is Installed

| Tool | Used for |
| --- | --- |
| Python 3.11, SASPy | Running SAS code in SAS OnDemand |
| Java | SASPy's connection |
| Ruff, pytest, pre-commit | Linting and testing the Python code |
| Node 22 | SASjs lint and markdownlint, which `make lint` downloads with `npx` |
| VS Code extensions | SAS, Python, Pylance, Ruff, markdownlint |

`.devcontainer/devcontainer.json` holds the image and extensions; `.devcontainer/setup.sh` installs
the packages. VS Code writes `.devcontainer/devcontainer-lock.json`, which pins the Node feature to
one version. Commit it when it changes.

## The SAS OnDemand Login

If no login is saved, the first new VS Code terminal asks for:

1. your user ID or email;
2. your password, which is not shown as you type and cannot contain a space;
3. your home region: `usw2` (US 1, the default), `usw2-2` (US 2), `euw1` (Europe 1), `apse1`
   (Asia Pacific 1) or `apse1-2` (Asia Pacific 2).

It then signs in once to test them. `make sas-check` and `make sas-run` ask too if the
login is still missing, and `make sas-login` asks at any time. Press Ctrl+C to skip.

| What | Where it is saved |
| --- | --- |
| User ID and password | `~/.authinfo` in the container, in plain text because SASPy needs that; only your user can read it |
| Home region | `git config sas.region`, in the clone's own settings |

Neither is committed. The login file is outside the repo, `.gitignore` lists its name, and CI fails
on a committed login. It lasts until you choose **Rebuild Container**; then you are asked again.

## Run SAS from VS Code

In the VS Code terminal:

| Command | What it does |
| --- | --- |
| `make sas-check` | Signs in and shows the SAS release |
| `make sas-run` | Runs the branch, checks the logs and pushes them |
| `make sas-login` | Changes the saved login or region |

To run your own SAS code, start `python` in the repo folder. SASPy finds the login by itself:

```python
import saspy

sas = saspy.SASsession()
result = sas.submit("proc means data=sashelp.class; run;", results="TEXT")
print(result["LOG"])
print(result["LST"])
sas.endsas()
```

If the connection fails, see [troubleshooting.md](troubleshooting.md).
