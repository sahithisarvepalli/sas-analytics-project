# Dev Container

A ready VS Code setup for editing, linting and running the SAS code.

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
| Ruff, pytest | Linting and testing the Python code |
| ShellCheck, check-jsonschema | Linting the shell scripts and the GitHub workflow |
| pre-commit | Running the lint for the files you commit |
| Node 24 | SASjs lint and markdownlint, which `make lint` downloads with `npx` |
| VS Code extensions | SAS, Python, Pylance, Ruff, markdownlint |

`.devcontainer/devcontainer.json` holds the image and extensions; `.devcontainer/setup.sh` installs
the packages. VS Code may also write `.devcontainer/devcontainer-lock.json`, which pins the Node
feature to one version. The repo does not have that file yet; commit it if you want the pin.

## The SAS OnDemand Login

If no login is saved, the first new VS Code terminal asks for:

1. your user ID or email;
2. your password, which is not shown as you type and cannot contain a space;
3. your home region, which is the code in your SAS Studio web address. The default is `apse1-2`;
   [troubleshooting.md](troubleshooting.md#set-up-and-check-the-connection) lists the others.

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
