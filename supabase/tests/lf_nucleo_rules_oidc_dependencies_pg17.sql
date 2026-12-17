-- Disposable carrier dependency slice only. No production materialization.
-- Cryptographic functions below are exact source from PG01, not a fake verifier.
CREATE SCHEMA IF NOT EXISTS private;
CREATE ROLE lf_pg01_oidc_recorder NOLOGIN;
CREATE ROLE lf_governance_owner_v3 NOLOGIN;
GRANT USAGE ON SCHEMA private TO lf_governance_owner_v3;
CREATE TABLE private.lf_typed_evidence_schema_registry_v3(schema_version text PRIMARY KEY,validator_version text NOT NULL,required_keys text[] NOT NULL,description text NOT NULL,active boolean NOT NULL DEFAULT true,registry_sha256 text NOT NULL,registered_by_execution_id text NOT NULL,registered_at timestamptz DEFAULT clock_timestamp());
ALTER TABLE private.lf_typed_evidence_schema_registry_v3 OWNER TO lf_governance_owner_v3;
CREATE TABLE public.lf_eventos(id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,evento_tipo text NOT NULL,entidad_tipo text NOT NULL,entidad_codigo text,descripcion text NOT NULL,severidad text NOT NULL,payload jsonb NOT NULL,origen text NOT NULL,created_by_execution_id text NOT NULL);
CREATE TABLE private.lf_pg01_oidc_jwks_v1(
 kid text PRIMARY KEY,
 kty text NOT NULL CHECK (kty='RSA'),
 n bytea NOT NULL CHECK (length(n) >= 256),
 e bytea NOT NULL,
 issuer text NOT NULL CHECK (issuer='https://token.actions.githubusercontent.com'),
 source_ref text NOT NULL,
 active boolean NOT NULL DEFAULT true,
 pinned_at timestamptz NOT NULL DEFAULT clock_timestamp());
ALTER TABLE private.lf_pg01_oidc_jwks_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.lf_pg01_oidc_jwks_v1 FROM PUBLIC, anon, authenticated, service_role;
CREATE POLICY pol_lf_pg01_oidc_jwks_recorder_select ON private.lf_pg01_oidc_jwks_v1 FOR SELECT TO lf_pg01_oidc_recorder USING (active);

CREATE FUNCTION private.fn_lf_pg01_b64url_v1(p text) RETURNS bytea
LANGUAGE sql IMMUTABLE STRICT SET search_path TO pg_catalog AS $fn$
 SELECT decode(rpad(translate(p,'-_','+/'),((length(p)+3)/4)*4,'='),'base64')
$fn$;
CREATE FUNCTION private.fn_lf_pg01_bytes_to_num_v1(b bytea) RETURNS numeric
LANGUAGE plpgsql IMMUTABLE STRICT SET search_path TO pg_catalog AS $fn$
DECLARE r numeric := 0; i int;
BEGIN FOR i IN 0..length(b)-1 LOOP r := r*256 + get_byte(b,i); END LOOP; RETURN r; END $fn$;
CREATE FUNCTION private.fn_lf_pg01_modpow_v1(b numeric, e numeric, m numeric) RETURNS numeric
LANGUAGE plpgsql IMMUTABLE STRICT SET search_path TO pg_catalog AS $fn$
DECLARE r numeric := 1;
BEGIN
 b := mod(b,m);
 WHILE e > 0 LOOP
   IF mod(e,2) = 1 THEN r := mod(r*b,m); END IF;
   e := div(e,2);
   IF e > 0 THEN b := mod(b*b,m); END IF;
 END LOOP;
 RETURN r;
END $fn$;
-- RSASSA-PKCS1-v1_5 / SHA-256 (RFC 8017 sec. 8.2.2) over "<header>.<payload>". Returns the kid or raises.
CREATE FUNCTION private.fn_lf_pg01_rs256_verify_v1(p_token text) RETURNS text
LANGUAGE plpgsql STABLE SET search_path TO pg_catalog, private AS $fn$
DECLARE h jsonb; k record; sig bytea; nlen int; s numeric; nn numeric; em bytea;
BEGIN
 IF coalesce(p_token,'') !~ '^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$' THEN RAISE EXCEPTION 'PG01_OIDC_TOKEN_MALFORMED'; END IF;
 BEGIN h := private.fn_lf_pg01_jwt_part_v1(p_token,1);
 EXCEPTION WHEN others THEN RAISE EXCEPTION 'PG01_OIDC_TOKEN_MALFORMED'; END;
 IF h->>'alg' IS DISTINCT FROM 'RS256' OR coalesce(h->>'kid','') = '' THEN RAISE EXCEPTION 'PG01_OIDC_ALG_INVALID'; END IF;
 SELECT * INTO k FROM private.lf_pg01_oidc_jwks_v1 WHERE kid = h->>'kid' AND active AND kty='RSA';
 IF NOT FOUND THEN RAISE EXCEPTION 'PG01_OIDC_KID_NOT_PINNED'; END IF;
 BEGIN sig := private.fn_lf_pg01_b64url_v1(split_part(p_token,'.',3));
 EXCEPTION WHEN others THEN RAISE EXCEPTION 'PG01_OIDC_SIGNATURE_INVALID'; END;
 nlen := length(k.n);
 IF length(sig) <> nlen THEN RAISE EXCEPTION 'PG01_OIDC_SIGNATURE_INVALID'; END IF;
 s := private.fn_lf_pg01_bytes_to_num_v1(sig); nn := private.fn_lf_pg01_bytes_to_num_v1(k.n);
 IF s >= nn THEN RAISE EXCEPTION 'PG01_OIDC_SIGNATURE_INVALID'; END IF;
 em := '\x0001'::bytea || decode(repeat('ff', nlen-3-51),'hex') || '\x00'::bytea
       || '\x3031300d060960864801650304020105000420'::bytea
       || sha256(convert_to(split_part(p_token,'.',1)||'.'||split_part(p_token,'.',2),'UTF8'));
 IF private.fn_lf_pg01_modpow_v1(s, private.fn_lf_pg01_bytes_to_num_v1(k.e), nn) <> private.fn_lf_pg01_bytes_to_num_v1(em) THEN
   RAISE EXCEPTION 'PG01_OIDC_SIGNATURE_INVALID'; END IF;
 RETURN k.kid;
END $fn$;


CREATE FUNCTION private.fn_lf_pg01_jwt_part_v1(p_token text, p_idx int) RETURNS jsonb
LANGUAGE sql IMMUTABLE STRICT SET search_path TO pg_catalog AS $fn$
 SELECT convert_from(decode(rpad(translate(split_part(p_token,'.',p_idx),'-_','+/'),
        ((length(split_part(p_token,'.',p_idx))+3)/4)*4,'='),'base64'),'UTF8')::jsonb
$fn$;

