#!/usr/bin/env python3
"""Bounded validator/builder for the EXISTING LF profile-owned BEGIN Issue body.

Pure preparation: no RPC, Github writes, role secret, Router modification, or
claim of admission. The signed GitHub OIDC/Edge runner remains sole writer.
"""
import argparse
import hashlib
import json
import sys

SCHEMA = 'LF_ROUTER_EXECUTION_PIPELINE_V1'
BEGIN = 'LF_PROFILE_NATIVE_BEGIN_REQUEST_V1'


def nonempty(x):
    return isinstance(x, str) and bool(x.strip())


def prepare(context, mode='GPT_NATIVE', *, expected_business='LF'):
    if not isinstance(context, dict):
        raise ValueError('LF_PROFILE_NATIVE_BEGIN_CONTEXT_NOT_OBJECT')
    if mode not in ('GPT_NATIVE', 'CLAUDE_NATIVE'):
        raise ValueError('LF_PROFILE_NATIVE_BEGIN_EXECUTOR_MODE_INVALID')

    # Do not accept a model-made, merely plausible Gate2 object as authority.
    # Full authoritative verification is server-side in the existing Edge.
    v = context.get('semantic_validation')
    s = context.get('stage1_payload')
    gate = context.get('gate2_derivation')
    if not all(isinstance(a, dict) for a in (v, s, gate)):
        raise ValueError('LF_PROFILE_NATIVE_BEGIN_CONTEXT_INCOMPLETE')
    name = v.get('selected_profile_code')
    original = s.get('texto_original')
    result = gate.get('gate2_result')
    if not isinstance(result, dict):
        raise ValueError('LF_PROFILE_NATIVE_BEGIN_GATE2_RECEIPT_MISSING')
    if (context.get('schema_version') != SCHEMA
        or context.get('status') != 'GATE2_DERIVED_PENDING_GOVERNED_ADMISSION'
        or context.get('transport_mode') != 'CONTEXT_TRANSPORT'
        or context.get('next_action') != 'HANDOFF_CONTEXT_TO_SELECTED_PROFILE'
        or context.get('terminal') is not False
        or context.get('effect_authority') is not False
        or context.get('downstream_execution_allowed') is not False
        or s.get('schema_version') != 'LF_ROUTER_STAGE1_V2'
        or not nonempty(s.get('negocio_codigo'))
        or (expected_business is not None and s.get('negocio_codigo') != expected_business)
        or not nonempty(original)
        or v.get('status') != 'VALID'
        or v.get('decision') != 'SELECTED'
        or not nonempty(name)
        or gate.get('status') != 'READY'
        or result.get('decision') != 'RESOLVED'
        or result.get('positive_target_refs') != [name]
        or result.get('allowed_scope') != [name]):
        raise ValueError('LF_PROFILE_NATIVE_BEGIN_GATE2_INVALID')

    # Check exact request lineage, not a substituted prompt or an old run.
    digest = hashlib.sha256(original.encode('utf-8')).hexdigest()
    if (v.get('request_sha256') != digest
        or result.get('request_sha256') != digest):
        raise ValueError('LF_PROFILE_NATIVE_BEGIN_REQUEST_SHA_MISMATCH')

    # Validate every existing stage boundary before transport. This is a
    # preflight only: Edge/DB independently recompute and attest each stage.
    route = context.get('route_result')
    transition = context.get('transition')
    selection = context.get('semantic_result')
    after = context.get('after_selection_result')
    gate_validation = gate.get('validation')
    if not all(isinstance(x, dict) for x in
               (route, transition, selection, after, gate_validation)):
        raise ValueError('LF_PROFILE_NATIVE_BEGIN_STAGE_CHAIN_INCOMPLETE')
    request = route.get('profile_selection_request')
    if not isinstance(request, dict):
        raise ValueError('LF_PROFILE_NATIVE_BEGIN_ROUTE_SELECTION_MISSING')
    channel = s.get('canal_candidato')
    if (s.get('es_operacion') is not True or s.get('ambiguo') is not False
        or s.get('downstream_execution_allowed') is not False
        or not nonempty(channel)
        or route.get('router') != 'ACT-0001'
        or route.get('negocio_codigo') != s.get('negocio_codigo')
        or route.get('canal_candidato') != channel
        or transition.get('router') != 'ACT-0001'
        or transition.get('status') != 'RESOLVED'
        or transition.get('channel') != channel
        or transition.get('transition_code') != 'PROFILE_SELECTION_REQUIRED'
        or transition.get('next_step') != 'profile_semantic_selection'
        or transition.get('effect_authority') is not False
        or transition.get('caller_selects_next_step') is not False):
        raise ValueError('LF_PROFILE_NATIVE_BEGIN_STAGE_ROUTE_INVALID')
    if (request.get('literal_request') != original
        or request.get('request_sha256') != digest
        or selection.get('request_sha256') != digest
        or gate_validation.get('request_sha256') != digest):
        raise ValueError('LF_PROFILE_NATIVE_BEGIN_REQUEST_SHA_MISMATCH')
    candidates = request.get('candidate_profiles')
    receipt = selection.get('semantic_receipt_sha256')
    catalog = request.get('catalog_sha256')
    if (not isinstance(candidates, list)
        or sum(isinstance(x, dict) and x.get('profile_code') == name
               for x in candidates) != 1
        or not nonempty(catalog)
        or v.get('catalog_sha256') != catalog
        or selection.get('catalog_sha256') != catalog
        or selection.get('decision') != 'SELECTED'
        or selection.get('selected_profile_code') != name
        or not nonempty(receipt)
        or after.get('profile_selection_receipt_sha256') != receipt
        or after.get('status') != 'READY_FOR_GATE2'
        or after.get('perfil_candidato') != name):
        raise ValueError('LF_PROFILE_NATIVE_BEGIN_STAGE_SELECTION_INVALID')
    if (gate_validation.get('status') != 'VALID'
        or context.get('current_step') != 'profile_gate2'
        or context.get('next_step') != 'PROFILE_HANDOFF_REQUIRED'
        or context.get('continuation_required') is not True
        or context.get('stop_allowed') is not False
        or context.get('handoff_authorized') is not False):
        raise ValueError('LF_PROFILE_NATIVE_BEGIN_STAGE_HANDOFF_INVALID')

    # Fail closed rather than transporting credentials by accident.
    forbidden = {'service_role', 'service_role_key', 'supabase_service_role_key',
                 'access_token', 'api_key', 'authorization', 'password',
                 'secret', 'bearer_token', 'private_key'}
    def has_secrets(x):
        if isinstance(x, dict):
            return any(str(k).lower() in forbidden or has_secrets(v) for k, v in x.items())
        if isinstance(x, list):
            return any(has_secrets(v) for v in x)
        return False
    if has_secrets(context):
        raise ValueError('LF_PROFILE_NATIVE_BEGIN_FORBIDDEN_CREDENTIAL_FIELD')

    # Same length guard as the CURRENT GitHub runner; preserve context exactly.
    if len(json.dumps(context)) > 55000:
        raise ValueError('LF_PROFILE_NATIVE_BEGIN_CONTEXT_TOO_LARGE')
    return {'schema_version': BEGIN, 'router_context': context, 'executor_mode': mode}


def main():
    parser = argparse.ArgumentParser(description='Validate canonical LF Gate2 for governed BEGIN')
    parser.add_argument('--mode', choices=('GPT_NATIVE', 'CLAUDE_NATIVE'), default='GPT_NATIVE')
    mode = parser.parse_args().mode
    context = json.load(sys.stdin)
    print(json.dumps(prepare(context, mode), ensure_ascii=False, separators=(',', ':')))

if __name__ == '__main__':
    try:
        main()
    except (TypeError, ValueError, json.JSONDecodeError) as ex:
        print(str(ex), file=sys.stderr)
        sys.exit(2)
