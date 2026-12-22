"""SASPy connection to SAS OnDemand for Academics, used by run_on_sas.py.

Holds no login: SASPy reads that from .authinfo (_authinfo on Windows) in your home folder.
Hosts and port come from https://support.sas.com/ondemand/saspy.html.
"""

import os
import shutil

SAS_config_names = ["oda"]
SAS_config_options = {"lock_down": False, "verbose": False, "prompt": False}

_region = os.environ.get("ODA_REGION", "usw2")
oda = {
    "java": shutil.which(os.environ.get("JAVA") or "java") or "java",
    "iomhost": [f"odaws01-{_region}.oda.sas.com", f"odaws02-{_region}.oda.sas.com"],
    "iomport": 8591,
    "authkey": "oda",
    "encoding": "utf-8",
}
