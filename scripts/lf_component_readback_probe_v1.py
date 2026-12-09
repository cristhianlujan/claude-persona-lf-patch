"""Send client-provided readback queries through the existing governed caller."""

import json
import os
import pathlib
import re
import time
import urllib.error
import urllib.request


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def require(condition, code):
    if not condition:
        raise SystemExit(code)


def run():
    queries = json.loads(os.environ["READBACK_QUERIES_JSON"])
    require(isinstance(queries, list) and 1 <= len(queries) <= 4, "READBACK_PROBE_BATCH_INVALID")
    opener = urllib.request.build_opener(NoRedirect)
    samples = []
    for case in queries:
        require(isinstance(case, dict) and set(case) == {"execution_id", "query"}, "READBACK_PROBE_CASE_INVALID")
        execution_id, query = case["execution_id"], case["query"]
        require(isinstance(execution_id, str) and re.fullmatch(r"EXEC-[A-Za-z0-9][A-Za-z0-9_-]{6,122}", execution_id),
                "READBACK_PROBE_EXECUTION_INVALID")
        require(isinstance(query, dict), "READBACK_PROBE_QUERY_INVALID")
        body = json.dumps({
            "action": "profile_operation_next_step_v1", "execution_id": execution_id,
            "component_readback": {
                "schema_version": "LF_COMPONENT_READBACK_V1", "authority_execution_id": execution_id, "query": query,
            },
        }, separators=(",", ":")).encode()
        req = urllib.request.Request(
            "https://mhwmirqcgxxukpctffuv.supabase.co/functions/v1/lf-profile-creator-governance-caller-v1",
            data=body, method="POST",
            headers={"Authorization": "Bearer " + os.environ["OIDC_TOKEN"], "Content-Type": "application/json"},
        )
        started = time.perf_counter()
        try:
            with opener.open(req, timeout=120) as response:
                received = response.read()
        except urllib.error.HTTPError as error:
            # A denied request has no positive readback evidence. Never include
            # the bearer or the raw server response in the workflow output.
            raise SystemExit(f"READBACK_PROBE_HTTP_{error.code}") from None
        elapsed = round((time.perf_counter()-started)*1000, 2)
        gateway = json.loads(received)
        runtime = gateway.get("result", {})
        view = runtime.get("component_readback", {})
        transport = runtime.get("transport", {})
        caller = gateway.get("caller", {})
        require(gateway.get("outcome") == "COMPONENT_READBACK_READY", "READBACK_PROBE_OUTCOME_INVALID")
        require(caller.get("run_id") == os.environ["GITHUB_RUN_ID"] and
                caller.get("workflow_sha") == os.environ["GITHUB_SHA"], "READBACK_PROBE_OIDC_RUN_MISMATCH")
        require(gateway.get("transport", {}).get("runtime_requests") == 1 and transport.get("database_queries") == 1,
                "READBACK_PROBE_DUPLICATE_QUERY")
        require(runtime.get("write_executed") is False and transport.get("additional_model_calls") == 0,
                "READBACK_PROBE_SIDE_EFFECT")
        require(view.get("version") == 1 and view.get("mode") == query.get("mode"), "READBACK_PROBE_VIEW_INVALID")
        samples.append({
            "execution_id": execution_id, "mode": view["mode"], "caller_method": caller.get("method"),
            "workflow_ref": caller.get("workflow_ref"), "run_id": caller["run_id"], "workflow_sha": caller["workflow_sha"],
            "transport_ms": elapsed, "request_bytes": len(body), "response_bytes": len(received), **transport,
            "components": [
                {"key": item["key"], "revision": item["revision"], "identity_state": item["identity"]["state"],
                 "effective_judge": item.get("evidence", {}).get("effective_judge")}
                for item in view.get("components", [])
            ],
            "dependency_states": [edge["state"] for edge in view.get("dependency_checks", [])],
            "pinned_revision": view.get("pinned_revision"),
            "checkpoint": {
                key: view.get("checkpoint", {}).get(key) for key in ("state", "seq", "effects_truncated")
            } if "checkpoint" in view else None,
        })
    pathlib.Path("lf-component-readback-probe.json").write_text(
        json.dumps({"samples": samples}, ensure_ascii=False, indent=2) + "\n", encoding="utf-8",
    )
    print(f"LF_COMPONENT_READBACK_PROBE_PASS calls={len(samples)} database_queries={len(samples)} model_calls=0")


if __name__ == "__main__":
    run()
