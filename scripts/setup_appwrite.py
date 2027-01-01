#!/usr/bin/env python3
"""Provision MovieDex's TablesDB schema in an existing Appwrite project."""

import argparse
import getpass
import json
import os
import re
import sys
import time
from urllib.error import HTTPError, URLError
from urllib.parse import urlsplit
from urllib.request import HTTPRedirectHandler, Request, build_opener


TABLES = {
    "watch_history": "Watch History",
    "user_list": "User List",
    "continue_watching": "Continue Watching",
}
STRING_COLUMNS = {
    "user_id": 36,
    "title": 512,
    "poster": 2048,
    "type": 32,
}
CREATE_PERMISSION = 'create("users")'


class AppwriteError(Exception):
    def __init__(self, status, message):
        super().__init__(message)
        self.status = status


def permission_scope(method, path):
    segments = path.strip("/").split("/")
    resource = "databases"
    if segments[2:3] == ["tables"]:
        resource = "tables"
    if segments[4:5] in (["columns"], ["indexes"]):
        resource = segments[4]
    access = "read" if method == "GET" else "write"
    return f"{resource}.{access}"


class NoRedirects(HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        # Keep the API key on the configured host.
        return None


class Appwrite:
    def __init__(self, endpoint, project_id, api_key):
        self.endpoint = endpoint
        self.headers = {
            "X-Appwrite-Project": project_id,
            "X-Appwrite-Key": api_key,
            "Accept": "application/json",
            "User-Agent": "MovieDex-Appwrite-Setup/1.0",
        }
        self.opener = build_opener(NoRedirects())

    def request(self, path, payload=None):
        method = "GET" if payload is None else "POST"
        request = Request(
            self.endpoint + path,
            data=None if payload is None else json.dumps(payload).encode(),
            headers={
                **self.headers,
                **({"Content-Type": "application/json"} if payload is not None else {}),
            },
            method=method,
        )
        try:
            with self.opener.open(request, timeout=20) as response:
                return json.load(response)
        except HTTPError as error:
            error_type = None
            with error:
                response_body = error.read(8192).decode("utf-8", errors="replace")
                try:
                    body = json.loads(response_body)
                    detail = body.get("message", error.reason)
                    error_type = body.get("type")
                except (ValueError, AttributeError):
                    detail = error.reason
            if error_type:
                detail = f"{error_type}: {detail}"
            message = f"{method} {path}: HTTP {error.code} ({detail})"
            cloudflare_1010 = error.code == 403 and re.search(
                r"\berror[\s-]+1010\b",
                f"{error.reason} {response_body}",
                re.IGNORECASE,
            )
            if cloudflare_1010:
                message += (
                    "\nCloudflare blocked the setup client (error 1010). "
                    "Ask the host administrator to allow API requests to this "
                    "Appwrite endpoint or provide an approved API endpoint."
                )
            elif error.code in (401, 403):
                scope = permission_scope(method, path)
                project_id = self.headers["X-Appwrite-Project"]
                message += (
                    f"\nUse a valid server API key from project {project_id!r} "
                    f"at {self.endpoint} with the {scope} scope."
                )
                if error.code == 403 and not error_type:
                    message += (
                        "\nThe response did not identify an Appwrite error. "
                        "If the key already has that scope, check the endpoint in "
                        "project settings and check whether its reverse proxy or "
                        "access policy blocks the request or strips X-Appwrite-Key."
                    )
            raise AppwriteError(
                error.code, message
            ) from error

    def ensure(self, path, create_path, payload):
        try:
            return self.request(path)
        except AppwriteError as error:
            if error.status != 404:
                raise
        try:
            resource = self.request(create_path, payload)
        except AppwriteError as error:
            if error.status != 409:
                raise
            return self.request(path)
        print(f"  created {path.split('/tables/', 1)[-1]}", file=sys.stderr)
        return resource

    def wait_until_available(self, path, resource):
        deadline = time.monotonic() + 120
        while resource.get("status") == "processing" and time.monotonic() < deadline:
            time.sleep(1)
            resource = self.request(path)
        status = resource.get("status")
        if status != "available":
            detail = resource.get("error") or f"status is {status!r}"
            raise RuntimeError(f"{path} did not become available ({detail})")
        return resource


def provision(appwrite, database_id):
    base_path = f"/tablesdb/{database_id}"
    try:
        database = appwrite.request(
            "/tablesdb", {"databaseId": database_id, "name": "MovieDex"}
        )
    except AppwriteError as error:
        if error.status != 409:
            raise
        database = appwrite.request(base_path)
    if database.get("enabled") is not True:
        raise RuntimeError(f"Database {database_id} is disabled")

    # One incompatible table must not keep the others from being created.
    failures = []
    for table_id, name in TABLES.items():
        print(f"Setting up {table_id}", file=sys.stderr)
        try:
            provision_table(appwrite, f"{base_path}/tables", table_id, name)
        except AppwriteError as error:
            if error.status in (401, 403):
                raise
            failures.append(f"{table_id}: {error}")
        except RuntimeError as error:
            failures.append(f"{table_id}: {error}")
        else:
            print(f"  {table_id} is ready", file=sys.stderr)
    if failures:
        raise RuntimeError("some tables need attention\n" + "\n".join(failures))


def provision_table(appwrite, tables_path, table_id, name):
    table_path = f"{tables_path}/{table_id}"
    table = appwrite.ensure(
        table_path,
        tables_path,
        {
            "tableId": table_id,
            "name": name,
            "permissions": [CREATE_PERMISSION],
            "rowSecurity": True,
            "enabled": True,
        },
    )
    if (
        table.get("enabled") is not True
        or table.get("rowSecurity") is not True
        or table.get("$permissions") != [CREATE_PERMISSION]
    ):
        raise RuntimeError(
            f"{table_path} must be enabled with row security and only "
            f"{CREATE_PERMISSION} at table level"
        )

    columns_path = f"{table_path}/columns"
    columns = [
        ("content_id", "integer", True, {}),
        ("added_at", "datetime", True, {}),
        *((key, "varchar", True, {"size": size})
          for key, size in STRING_COLUMNS.items()),
    ]
    if table_id == "continue_watching":
        columns.extend([
            ("season", "integer", False, {}),
            ("episode", "integer", False, {}),
            ("position_ms", "integer", True, {}),
            ("duration_ms", "integer", True, {}),
        ])
    for key, kind, required, options in columns:
        path = f"{columns_path}/{key}"
        column = appwrite.ensure(
            path,
            f"{columns_path}/{kind}",
            {"key": key, "required": required, **options},
        )
        column = appwrite.wait_until_available(path, column)
        accepted_types = {"varchar", "string"} if kind == "varchar" else {kind}
        if (
            column.get("type") not in accepted_types
            or column.get("required") is not required
            or column.get("array")
            or (options and column.get("size", 0) < options["size"])
        ):
            raise RuntimeError(f"{path} has an incompatible definition")

    indexes_path = f"{table_path}/indexes"
    index_path = f"{indexes_path}/by_user"
    index = appwrite.ensure(
        index_path,
        indexes_path,
        {"key": "by_user", "type": "key", "columns": ["user_id"]},
    )
    index = appwrite.wait_until_available(index_path, index)
    if index.get("type") != "key" or index.get("columns") != ["user_id"]:
        raise RuntimeError(f"{index_path} has an incompatible definition")


def appwrite_id(value):
    if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]{0,35}", value):
        raise argparse.ArgumentTypeError("expected a valid Appwrite ID (1–36 characters)")
    return value


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--endpoint", required=True, help="Project API endpoint ending in /v1")
    parser.add_argument("--project-id", required=True, type=appwrite_id)
    parser.add_argument("--database-id", default="moviedex", type=appwrite_id)
    args = parser.parse_args()

    endpoint = args.endpoint.rstrip("/")
    parts = urlsplit(endpoint)
    if (
        parts.scheme not in ("http", "https")
        or not parts.hostname
        or parts.username is not None
        or parts.query
        or parts.fragment
        or not parts.path.endswith("/v1")
    ):
        parser.error("--endpoint must be an Appwrite API URL ending in /v1")

    api_key = os.environ.get("APPWRITE_API_KEY", "").strip()
    if not api_key and sys.stdin.isatty():
        api_key = getpass.getpass("Appwrite server API key: ").strip()
    if not api_key:
        parser.error("set APPWRITE_API_KEY or run interactively to enter the server key")
    if not re.fullmatch(r"[\x21-\x7e]+", api_key):
        parser.error(
            "the server API key contains whitespace or invalid characters. "
            "Copy only the key value from Appwrite."
        )

    try:
        provision(Appwrite(endpoint, args.project_id, api_key), args.database_id)
    except (AppwriteError, RuntimeError, URLError, TimeoutError, ValueError) as error:
        print(f"Appwrite setup failed: {str(error).replace(api_key, '[redacted]')}",
              file=sys.stderr)
        return 1

    print(json.dumps({
        "APPWRITE_ENDPOINT": endpoint,
        "APPWRITE_PROJECT_ID": args.project_id,
        "APPWRITE_DATABASE_ID": args.database_id,
        "APPWRITE_WATCH_HISTORY_COLLECTION": "watch_history",
        "APPWRITE_USER_LIST_COLLECTION": "user_list",
        "APPWRITE_CONTINUE_WATCHING_COLLECTION": "continue_watching",
    }, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
