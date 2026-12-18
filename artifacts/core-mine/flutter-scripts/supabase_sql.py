#!/usr/bin/env python3
"""Run explicitly authorized SQL against this project's existing Supabase.

Reads SQL from stdin. Credentials remain in the environment and are never logged.
Use --apply only after authorization to change the external database.
"""

import argparse
import json
import os
import sys
import urllib.error
import urllib.request


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apply", action="store_true")
    args = parser.parse_args()
    token = os.environ.get("SUPABASE_ACCESS_TOKEN")
    if not token:
        sys.exit("SUPABASE_ACCESS_TOKEN is not configured.")
    query = sys.stdin.read()
    if not query.strip():
        sys.exit("SQL input is empty.")
    request = urllib.request.Request(
        "https://api.supabase.com/v1/projects/ixfrmsbzuvilntgiokdz/database/query",
        data=json.dumps({"query": query, "read_only": not args.apply}).encode(),
        headers={
            "Authorization": f"Bearer {token}",
            "Content-Type": "application/json",
        },
        method="POST",
    )
    try:
        with urllib.request.urlopen(request, timeout=90) as response:
            print(response.read().decode())
    except urllib.error.HTTPError as error:
        # SQL API errors do not contain the management credential.
        print(error.read().decode(), file=sys.stderr)
        sys.exit(f"Supabase SQL request failed (HTTP {error.code}).")


if __name__ == "__main__":
    main()
