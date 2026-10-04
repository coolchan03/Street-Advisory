"""Street-owned entrypoint for the portable SearXNG sidecar.

The ownership token remains visible in the Windows process command line so
Street can prove process ownership before stopping the localhost listener.
"""
import argparse
import runpy
import sys

parser = argparse.ArgumentParser(add_help=False)
parser.add_argument("--street-owner-token", required=True)
parser.parse_known_args()
sys.argv = ["searx.webapp"]
runpy.run_module("searx.webapp", run_name="__main__")
