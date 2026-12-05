-- Autorizacion 01/12/2026 10:51 Lima. Estándar v2.1 Drive 1YdgFrTkJfHffve8A9py2JK6NS-ZweNzd SHA256 e75c5e0522fef6f1b4c2de1e24b38848cde3e0906412d67d595e9ae1e76bcf7d; precedente S22-BD.
-- Solo capa_ejecucion, conserva 005 histórica y todos los paquetes/versiones.
BEGIN;
CREATE TEMP TABLE onb_capa_map(codigo text PRIMARY KEY,version integer NOT NULL,hash text NOT NULL,hash_paquete text NOT NULL,capa text NOT NULL CHECK(capa IN ('BACKEND','FRONTEND','AMBOS')),motivo text NOT NULL) ON COMMIT DROP;
INSERT INTO onb_capa_map VALUES
('SALY-ONB-001',2,'c90423ac952222ec21a34275fab20094960cef39f95a19515c4eda7106465e7e','159981183c492b945e44d69c013c711dabbc3a409ba214b8cdfe0aad9ca0045d','BACKEND','Definición de estados independientes.'),
('SALY-ONB-002',2,'0f86d96d3544daee46c8b2a3d27c67b7605727d1d27fa6f78502bd627198bc41','0874ac65bb29e9ca451a6baef6c47205f2c2f4a1b9361bc9b07420358f7448c8','AMBOS','Digitación/Continuar y consulta de elegibilidad.'),
('SALY-ONB-003',2,'398131b18d73e33064e92fb32cd4e6c624e803c2165b972099b1c934053e103e','310538fee6fa607c08632129273cbae67bc51834701038421c91bf19f83c5b12','BACKEND','Validación nacional/integración.'),
('SALY-ONB-004',1,'d5e506841d8cf216a9a6821ffdd315040afcf3bbd5772a7e949dd1db9846b7be','ddd9242a89efa7c556bbed4813e41c0838ddc9359b5b93dbc2f40621b34fd1ed','AMBOS','Edición/precarga visible y fuente/permisos server-side.'),
('SALY-ONB-005',1,'b2242b83ff1e01369cc2d017c65ca63a60350942e28051919449a290bcf3c962','2be835bb2a186f15c9f21ff747be9ff3dad456f1fc94812f4bef68c7715e3e3e','AMBOS','Captura documento/video y control de cumplimiento; histórica.'),
('SALY-ONB-005A',1,'7ad03fdcb1cb054edd609fb9ed9856fe45d38d69603be1e8905dfb55e81c967f','836913ddc33da63237f2be81502477a9965a111b87465482d1a286fab35430fc','AMBOS','Captura escaneo y exigencia/protección por ruta.'),
('SALY-ONB-005B',1,'87bfc892a917f3c35efeaa8625f09c18d6d35e024f2a3be414bd5b0292ccdccb','bf381ba17ce577c859aa3f1ab364d1ba47b30c9bbb5a1195ae550c6194a101b9','AMBOS','Captura video y control independiente.'),
('SALY-ONB-006',3,'0bfc911eb6dba0f3d2bb2e60cc7f408c403d1499188178500f673afd3f29da59','770e47395331ffe11331d512e2e789c79621070efc0601237471fb5feee16e12','BACKEND','Solicitud idempotente y notificación.'),
('SALY-ONB-007',1,'6b24d895d555dbf659f36bb3006ec18f7142b4d8741e1d9078e9ffa75a3d2e12','e515d5f2f5117e632c2d25fde7163980c8d3ebc53b82ffcf860929f3843d493d','BACKEND','Permiso exclusivo CHECKER.'),
('SALY-ONB-008',2,'a9d991866a72fc5b62c824a743cdc4d021490ee15acfe2aebaf658bace5012da','963d92ad4119e5fc22292d007fca18caf191893e52c6f1491b88062a8d8bdbce','BACKEND','Prohibición de persistencia de copias.'),
('SALY-ONB-009',1,'dd90da3c5a93f58e4081756296d41e05a4deee75da90e0ab96b33ec71a337ac1','e8ad5490a5c9711ea3722f5f8085fe3b1534928fd74f93fbd3580aadb160f4e2','BACKEND','Baja y motivo gobernado.'),
('SALY-ONB-010',2,'01951386e6602bf0000b7f5966310344ee5f109bf3802b6f431278153e457394','77e3904e01ff8849d927d9d65b76c293b6ba8172a41749c6e4b03013f1d6532b','AMBOS','Respuesta genérica/avance y elegibilidad en servidor.'),
('SALY-ONB-011',2,'a1ea953b254f70f4695f0ce7b55374b14a42d1790ad2f71027ee5482affee1b7','5c89072c1f7b1606cf88c958cd750df77f28b49edb0a590dcf5d8d4ecd8738f7','BACKEND','Umbral y bloqueo biométrico.'),
('SALY-ONB-012',1,'f87594d3a7bd158d785dc3cbf257a806f1d90feb7f0c23a68ee55eed833ae36f','77d7a79f15a6eb23a3ead1e1a5900ab72ca81d2675a578e12c91421c4e6250f7','BACKEND','Desbloqueo autorizado por Soporte.'),
('SALY-ONB-013',1,'1a2da6c37ca5bdb5dbdd2fe54defa279016153127865a268459da996b36f6867','e2e2a98ade15a4024c61cffa5e051367bc616dab2ff5c4d379d4395ab109993e','AMBOS','Canales de alta/Activar y reactivación autorizada.'),
('SALY-ONB-014',1,'fb0dafe4c81135de43e7b94279592baa1e4db83705f9d49905d1399a5d3ca9d7','dd0878868caaea64278b1603af32c40483c5460d55a2861d0fbd90e6f1bff4e9','BACKEND','Enrutamiento CHECKER.'),
('SALY-ONB-015',1,'73d997b2fee375313f751251f2dda43c8f7b99b186871487d7b4e8f8fa643fb5','cb5d8191b9bba9a07fd0f85c660a2ba2382c8ee2a2f71113bd8d2936ae509c5c','BACKEND','Autoaprobación autorizada.'),
('SALY-ONB-016',1,'15d0fb0c887571a6d1261784d34807117beb80d1e079db3c0ebda8d307535235','d4b13ff544305f87e09c8237ea76f92fa530504c78d542f22e4cb768087b804b','BACKEND','Nuevo contrato tras reactivación y preservación anterior.'),
('SALY-ONB-017',2,'cc2e7c17d20f2ee42f2d7a30595aa8099034dfc17504edf97ac5685795f6975a','bd052a1e3a1ffef8d280cc07d10745586ccc8174105065e189c6b5bcbdc65753','BACKEND','Cierre contractual por baja.'),
('SALY-ONB-018',3,'e726a5cd9f00c32347bcc488a2012772922d29fb121950ffa3868c0e6a463e11','42846d5d386303999d65cc6dc3eb790834905dd226816183740a7532713415ba','BACKEND','Resolución de fuente válida de revalidación.'),
('SALY-ONB-019',3,'8d6572723c86b4ce1157a9c3c5855bdf6cae404413dfa4578a202945e9bc7b10','ec37d340816f7e632ffcbb1d8576f451e55dfb77f6bad509ee241d60a18412ce','AMBOS','Aceptaciones/captura separadas y control obligatorio previo.'),
('SALY-ONB-020',2,'355bc62813ed82695f5bed875778b4ffbcc5c2d5f91ff9de107ac0272f06143b','1bd3e76736b442159437317c655268e94616a309d4492cdfb31a5ace01e00651','BACKEND','Gate de producción.'),
('SALY-ONB-021',2,'81721c82dfc5b365b64c0ad5f792fc3aa9110e52e3df08df7bd3f25d2639d2a9','72738e378aba98f0b7c2497e3a62c8b2ee72234fd43ea547323e9a2ce1e7bf37','AMBOS','Detener avance/captura y reintentar; seguridad y no baja.'),
('SALY-ONB-022',1,'ee015c2d51864f8b2b70e5c06522ddaa5db5574e9c0827c5a2730afd56d87c65','f4ad1cd5a3d6a6d72437fc429f3515445f11d8db1c2ba5dc520dc4f0743d1478','AMBOS','Visibilidad limitada RRHH y estado/permisos.'),
('SALY-ONB-023',2,'36d2db02197bcc283e8c6198bc536fc3dd4bbc54345a8fc36f3d7096bc926e13','072f9550a3c721dca4c93035c404637d7fa204994057646f16a621b546f95f90','BACKEND','Clasificación/persistencia identidad exitosa.'),
('SALY-ONB-024',1,'84aa18a84f180d19e448992703f238575134ad5fc21f0b0099a533cfbd71f156','a554f36b881cd92e1f2842bb98e8071229b3adb42aacfa5cf7bd69e6a7830ea4','BACKEND','Retención contractual.'),
('SALY-ONB-025',2,'bbeb433d322ce1da11006e306e4383b363ea060aa780fa3d522deab36aae3171','d9b8707c9b9dcda4fbbde89ef2bb4fe4636adba10e70c6d993ff6b807341b603','BACKEND','Retención biométrica incompleta.'),
('SALY-ONB-026',2,'4dbcac550128a9acd803e0d2956c48a35a4dbb94f41b58073d1f725469793fb0','5eb8efac70a033b1463c29c1a84ad050160fb6fc8c589afd16e8748b9488a88e','BACKEND','Retención biométrica exitosa.'),
('SALY-ONB-027',1,'3e3a4a82b8d93e1785c19aa6a9668f1a549591115a27fc8984e40239f89a1187','0ae014dd52ada1727276c0b965f394fa125703ec13d91e37f350d0497af125bf','AMBOS','Captura/selector de cuenta/CCI y catálogo/persistencia.'),
('SALY-ONB-028',1,'f55e2b09358bbcf6612593829d156efddc80e605651d219443e7824c7333e6dd','4f7dc23b0a7d9aa1bef2eebffb50cfdbadafc3b5d4709efc3d3d36c129ac1722','AMBOS','Edición/corrección y revalidación/trazabilidad.'),
('SALY-ONB-029',1,'e38193f36325f305b7f61267287c53df9fbef7bae6dff48fd170501d52b905ef','17660918fabb7c89298ff34b327b98a8ab7629ea4fd9ac79a57dd86b668098fd','BACKEND','Definición aprobación Legal; gate 020.'),
('SALY-ONB-030',1,'9e665371f46de8b83f5ca52a9e727f36a0c3a8562111e381f58d02d6e5d432b1','5dcc1268bc12683c3348314c3068ce55fd91c2413be0ff2547ea687328863181','BACKEND','Gobierno de parámetros.'),
('SALY-ONB-031',1,'5983065d0fafa5212c936cf78e044c84fd6f729983b3046ecb8b8d3750d6deb8','a3e6d027ee87ec8b7da307d1c32b9826859dfa45243e74237ab9b4c02271891d','BACKEND','Elegibilidad y autorización RRHH.'),
('SALY-ONB-032',1,'2f52aa6a97cfc9fb620c8f1962f80811f1c680d88940923d73584c253b86b909','93815128a02e6391954516f33fd6c7d3aba53b3658e7c0654ee9a43f479eae86','AMBOS','Visor temporal sin descarga y acceso/auditoría.'),
('SALY-ONB-033',1,'e6a893381e8776750b9b628d36a3eb4fbfa55694dfa51109d4f6b91f92e305ce','ed8a7486c970d60da469ebf7bbb624d5f549f8bd0151cce7236e1c1a9d7cca9d','BACKEND','Eventos de cómputo retención.'),
('SALY-ONB-034',1,'a1e09b4b89f9ec944d913368f267ddd869fa64f5da317505c24736f1f3acb8ee','f3186e3c07db192e956472f2173abe41b6120e9cd9cfa0fa32fc6107be5affa6','BACKEND','Almacenamiento biométrico único.'),
('SALY-ONB-035',1,'08801c441da619808ab8a5bb395fb88e65dc997b8e1bf0e33a1396f6998059bb','b18b559429dd050b5599fe655225bd46ad51a42e4b0889467c011e13fe6dca41','BACKEND','Auditoría de integraciones.'),
('SALY-ONB-036',1,'11b61bb7184aa13f9937f202588a46ec58cd71513957e0dddb307027d16c04b1','e4984cb19e3b7c046a69167d37cfa0b489dcc74cc52c0a3244b1b920d74ab875','AMBOS','Retomar paso válido en cliente y vigencia/vínculo servidor.'),
('SALY-ONB-037',1,'1c5fa59d2d50d9061eac3ca26a8095059692628d14f07f87cff852fd70200413','03fc9e7181733a5b5fac168334ab7e8f676c1fa66e75b384ab2bd9db2464e92b','AMBOS','Frontend orienta; backend decide, explícito.'),
('SALY-ONB-038',1,'12464bc7a3ce9bd19356155be0753f2da52e8fc48c4d69c858bf4aed5cfa7e9f','1edd0db545809e3c855d35e6f738f50e6e27beb6454f498d1d96d363af29e3f5','AMBOS','Selector bandera/prefijo y catálogo/revalidación.'),
('SALY-ONB-039',1,'0aee01c83d13835dcea4e987f7456419acba52edd0a65ffb1921d1f609724a67','782e7367dc2eddb5e4ce223e13265496fc2eb4b6ae7c99cf7db3897b773845bb','BACKEND','Política anti-enumeración.'),
('SALY-ONB-040',1,'fd28a917f203f9283008b29c81522c0ae8f7ca27d0a69fc7e76cd059b517b8a4','40187dfb7aa05e5a1a647d264b7b579e1d83f4cecfa742010d23bb1b8d1dffbc','BACKEND','Enrutamiento/emisión OTP autorizada.'),
('SALY-ONB-041',1,'d917d45332e8409242591fa5b2225374a9a9e23156dc8b67e123ddbceb1a6c92','51138170700c3f52a029aae720f8b55c93555bff50aad4a52a3ea6b030faee18','BACKEND','Contadores, vigencia y bloqueos OTP.'),
('SALY-ONB-042',1,'8eea262909fce19dd4a266a81054ed365ce22a7be42ef330df3f858913c0719a','1361992bb2038191ed85e9090e8a6dfd224e2a6057531cc1dc0d1b58505a907e','AMBOS','Preguntas/detalle condicional PEP y controles.'),
('SALY-ONB-043',1,'0c183337725d141cec7855e14055e144850ab291bfae73e5a222f55962bee455','e1f25792e68c2988a5528589e2deb3d1bdfed991cbf005a7c041e6d97e2352af','BACKEND','Repositorio y evidencia legal.'),
('SALY-ONB-044',1,'565c85fdac3fee2d4e949606eb0a0537b0409024f0e07b103ea6d6f2c60514e4','862ab4d3221f1865d20a7ebe7259e98f5589a3b6f2e76e0cf045c8d363a42787','BACKEND','Titularidad y elegibilidad de rutas.'),
('SALY-ONB-045',1,'0b5c89b3bfa84b9273b7529b238a56c572b9c718415570e903127837ad13df39','1940fabc07a687acd6ce98859713ec2433f4f0edf884d2d22815c100152e32c9','AMBOS','Omisión de pantalla/error/continuidad y aplicabilidad/auditoría.'),
('SALY-ONB-046',1,'75742159134304bb006b05b964c92ad5ce607efd8a8927666d7bfc79ef3b5a11','2b4cad877912cfe1b1308b1c5097d36bd1cff82de14f965894ae06aa73cee380','AMBOS','Componente seguro de captura y confirmación/custodia.'),
('SALY-ONB-047',1,'48da00fa0a0c835191632b6409958e094b3246292b92d9c5e9718d854c7dda31','aa7c17cab6bc22a97ff0054cb47d13a08eeea377ccfbf05bbb48bf6b4b9c3993','AMBOS','Guía/selector/reintento y autorización/reconciliación.'),
('SALY-ONB-048',1,'1ae16a60bd25b1dc22344733fcc8037e57e48e37838b8bb41cbbe8f419a78bee','d1ed86906d3f4e7f54a8f76c24ccd9073789417689996ef49402ba922dbb9b7c','AMBOS','Confirmación/CTA/estado visible y resultado/habilitación.'),
('SALY-ONB-049',1,'829c92fc0630ea280dab73b5eb5a5d500acc275ec8b780c73f2c5906a7478261','73f67765ee37c9c4e3a04abe9e0d3f4ee476c9037c261259710f8d210b12324b','BACKEND','Orden y costo por proveedor.'),
('SALY-ONB-050',1,'751fd759fe64cd4c82a9af6ca425bec24c7c81cf0dbb85df5f70ab21f520eb23','4e58ffe284b5a91841cf338b55e17113d893e034cd72415f80b3208e02c95208','AMBOS','Presentación/firma separada y método/versión/confirmación.'),
('SALY-ONB-051',1,'51e0c80e67959f9601575efe855f3e4a5aafe83ddfdaa42cae80c39b6750aec2','62f3af552552c724305f24c457069fdc7892ca05d90834074462a09a9da2ae15','AMBOS','Guía dinámica/confirmación y validación/custodia.'),
('SALY-ONB-052',1,'91f832bd7a72c8159b2900f2e6b63b9b7a02e25fe916b573c3a26ad1e07a18a6','d5e3164bf6bf8dc2f8a1473440d5f11ed97ec186fa524ca19419caeb41ad2c00','AMBOS','Descarga/reenvío y autorización/entrega/auditoría.'),
('SALY-ONB-053',1,'376306064c123f8ae7f7d5c28bdd99b5a08d4fb2175e059ba60bd0058a867443','f407cfca4928a4427d7d552e7da36fa7402037c2214f59d99f7677c470b0cc07','AMBOS','Interfaz consume plan/estados; servidor resuelve y valida.'),
('SALY-ONB-054',1,'6ac107c1c20f97a7e9e981c1b61149b10d3b411322ce0fc4b334e75c71c78ada','be90306e1955d64c1f60a35c862e6b832e3f08496a29c818f4455ea1b203597c','BACKEND','Persistencia idempotente.'),
('SALY-ONB-055',1,'c607fb6d0f8215f5dc864918b739544970d8a7f94b561a0f2e8306c4e751e3e0','dc430e665e2d3e00bae67fccc40effd756db4f86d3ed4559263f7789255f5689','BACKEND','Retención y archivo seguro.'),
('SALY-ONB-056',1,'3018ad3304adced90523e986ff235f69341bd6f4b623aa143063b2cea3fda857','a524b37127b9ecb4a1dabac47523b83f370d28fb13fb1ab7cdbd4a76088a3f20','BACKEND','Separación/promoción de evidencia.'),
('SALY-ONB-057',1,'5cf94ca15018815bfa7c3cb014518a8d8e5b8afa451013c53beb66b0f12564f7','405efc18484baf6783a068bfc9750352a44e4ac6c4823bb958dba6f026b6f845','BACKEND','Contador y bloqueo dispositivo.'),
('SALY-ONB-058',1,'ea03933549158c80e3208768c09348488bca2717bda27ce21065e8b68e18d712','0085aaaedb51ec54ae7f498d9062753dbe2e2e89937b3661cdaffe46aaafbb6f','BACKEND','Contador y reset biométrico.'),
('SALY-ONB-059',1,'436303e6d6352923d9a7857a95101016ae327e41f0ea1d9aff532e9c139ae76d','54affff109883687364a05621c59f0ad257b62700f02e8f3f999fbc7a16ed0d6','BACKEND','Auditoría inmutable.');
DO $onb$
DECLARE original jsonb; m jsonb; t record; got text; before_data jsonb; after_data jsonb; before_layers jsonb; after_layers jsonb; expected_layers jsonb; changed jsonb; counts jsonb; digest_before text; digest_after text; n int:=0;
BEGIN
 PERFORM r.codigo FROM saly.nucleo_reglas r WHERE r.codigo LIKE 'SALY-ONB-%' ORDER BY r.codigo FOR UPDATE;
 SELECT jsonb_agg(to_jsonb(a) ORDER BY codigo) INTO original FROM onb_capa_map a;
 FOR t IN SELECT * FROM (VALUES
 ('positive',original,'OK'),
 ('missing',original-0,'ONB_CAPA_COUNT'),
 ('invalid_enum',jsonb_set(original,'{0,capa}','"INVALIDA"'::jsonb),'ONB_CAPA_ENUM_OR_REQUIRED'),
 ('duplicate',jsonb_set(original,'{0,codigo}',original->1->'codigo'),'ONB_CAPA_DUPLICATE'),
 ('out_scope',jsonb_set(original,'{0,codigo}','"SALY-OUT-001"'::jsonb),'ONB_CAPA_SCOPE'),
 ('stale_version',jsonb_set(original,'{0,version}',to_jsonb(999999)),'ONB_CAPA_PRESTATE'),
 ('stale_hash',jsonb_set(original,'{0,hash}',to_jsonb(repeat('0',64))),'ONB_CAPA_PRESTATE'),
 ('stale_package',jsonb_set(original,'{0,hash_paquete}',to_jsonb(repeat('0',64))),'ONB_CAPA_PRESTATE'),
 ('format','{}'::jsonb,'ONB_CAPA_FORMAT')
 ) x(nombre,entrada,esperado) LOOP
  m:=t.entrada;
  SELECT CASE
 WHEN jsonb_typeof(m) IS DISTINCT FROM 'array' THEN 'ONB_CAPA_FORMAT'
 WHEN jsonb_array_length(m)<>61 THEN 'ONB_CAPA_COUNT'
 WHEN EXISTS(SELECT 1 FROM jsonb_to_recordset(m) a(codigo text,version integer,hash text,hash_paquete text,capa text,motivo text) WHERE codigo IS NULL OR version IS NULL OR hash IS NULL OR hash_paquete IS NULL OR capa IS NULL OR capa NOT IN ('BACKEND','FRONTEND','AMBOS') OR coalesce(btrim(motivo),'')='') THEN 'ONB_CAPA_ENUM_OR_REQUIRED'
 WHEN (SELECT count(DISTINCT a->>'codigo') FROM jsonb_array_elements(m) a)<>61 THEN 'ONB_CAPA_DUPLICATE'
 WHEN EXISTS(SELECT codigo FROM saly.nucleo_reglas WHERE codigo LIKE 'SALY-ONB-%' EXCEPT SELECT a->>'codigo' FROM jsonb_array_elements(m) a)
 OR EXISTS(SELECT a->>'codigo' FROM jsonb_array_elements(m) a EXCEPT SELECT codigo FROM saly.nucleo_reglas WHERE codigo LIKE 'SALY-ONB-%') THEN 'ONB_CAPA_SCOPE'
 WHEN EXISTS(SELECT 1 FROM jsonb_to_recordset(m) a(codigo text,version integer,hash text,hash_paquete text) LEFT JOIN saly.nucleo_reglas r ON r.codigo=a.codigo LEFT JOIN saly.nucleo_regla_versiones v ON v.regla=a.codigo AND v.version=a.version WHERE r.estado IS DISTINCT FROM 'CANDIDATA' OR r.capa_ejecucion IS NOT NULL OR v.estado IS DISTINCT FROM 'CANDIDATA' OR v.hash IS DISTINCT FROM a.hash OR saly.nucleo_hash_paquete_v1(a.codigo,a.version) IS DISTINCT FROM a.hash_paquete) OR (SELECT count(*) FROM saly.nucleo_regla_versiones WHERE regla LIKE 'SALY-ONB-%' AND estado='CANDIDATA')<>61 THEN 'ONB_CAPA_PRESTATE'
 ELSE 'OK' END INTO got;
  IF got IS DISTINCT FROM t.esperado THEN RAISE EXCEPTION 'ONB_CAPA_VECTOR_FAIL % expected=% got=%',t.nombre,t.esperado,got; END IF;
  n:=n+1;
 END LOOP;
 IF n<>9 THEN RAISE EXCEPTION 'ONB_CAPA_VECTOR_COUNT'; END IF;
 m:=original;
 SELECT CASE
 WHEN jsonb_typeof(m) IS DISTINCT FROM 'array' THEN 'ONB_CAPA_FORMAT'
 WHEN jsonb_array_length(m)<>61 THEN 'ONB_CAPA_COUNT'
 WHEN EXISTS(SELECT 1 FROM jsonb_to_recordset(m) a(codigo text,version integer,hash text,hash_paquete text,capa text,motivo text) WHERE codigo IS NULL OR version IS NULL OR hash IS NULL OR hash_paquete IS NULL OR capa IS NULL OR capa NOT IN ('BACKEND','FRONTEND','AMBOS') OR coalesce(btrim(motivo),'')='') THEN 'ONB_CAPA_ENUM_OR_REQUIRED'
 WHEN (SELECT count(DISTINCT a->>'codigo') FROM jsonb_array_elements(m) a)<>61 THEN 'ONB_CAPA_DUPLICATE'
 WHEN EXISTS(SELECT codigo FROM saly.nucleo_reglas WHERE codigo LIKE 'SALY-ONB-%' EXCEPT SELECT a->>'codigo' FROM jsonb_array_elements(m) a)
 OR EXISTS(SELECT a->>'codigo' FROM jsonb_array_elements(m) a EXCEPT SELECT codigo FROM saly.nucleo_reglas WHERE codigo LIKE 'SALY-ONB-%') THEN 'ONB_CAPA_SCOPE'
 WHEN EXISTS(SELECT 1 FROM jsonb_to_recordset(m) a(codigo text,version integer,hash text,hash_paquete text) LEFT JOIN saly.nucleo_reglas r ON r.codigo=a.codigo LEFT JOIN saly.nucleo_regla_versiones v ON v.regla=a.codigo AND v.version=a.version WHERE r.estado IS DISTINCT FROM 'CANDIDATA' OR r.capa_ejecucion IS NOT NULL OR v.estado IS DISTINCT FROM 'CANDIDATA' OR v.hash IS DISTINCT FROM a.hash OR saly.nucleo_hash_paquete_v1(a.codigo,a.version) IS DISTINCT FROM a.hash_paquete) OR (SELECT count(*) FROM saly.nucleo_regla_versiones WHERE regla LIKE 'SALY-ONB-%' AND estado='CANDIDATA')<>61 THEN 'ONB_CAPA_PRESTATE'
 ELSE 'OK' END INTO got;
 IF got IS DISTINCT FROM 'OK' THEN RAISE EXCEPTION '%',got; END IF;
 SELECT jsonb_build_object('saly.nucleo_reglas',(SELECT coalesce(jsonb_agg(to_jsonb(x)-'capa_ejecucion' ORDER BY codigo),'[]'::jsonb) FROM saly.nucleo_reglas x),
'saly.nucleo_regla_versiones',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY regla,version),'[]'::jsonb) FROM saly.nucleo_regla_versiones x),
'saly.nucleo_aplicaciones',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY regla,nodo),'[]'::jsonb) FROM saly.nucleo_aplicaciones x),
'saly.nucleo_regla_pruebas',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.regla,x.version,x.n),'[]'::jsonb) FROM saly.nucleo_regla_pruebas x),
'lf_ops.nucleo_reglas',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY codigo),'[]'::jsonb) FROM lf_ops.nucleo_reglas x),
'lf_ops.nucleo_regla_versiones',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY regla,version),'[]'::jsonb) FROM lf_ops.nucleo_regla_versiones x),
'lf_ops.nucleo_aplicaciones',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY regla,nodo),'[]'::jsonb) FROM lf_ops.nucleo_aplicaciones x),
'lf_ops.nucleo_regla_pruebas',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.regla,x.version,x.n),'[]'::jsonb) FROM lf_ops.nucleo_regla_pruebas x),
'lf_ops.lf_nucleo_cobertura_legada',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY legacy_id,nucleo_codigo,version_nucleo),'[]'::jsonb) FROM lf_ops.lf_nucleo_cobertura_legada x)) INTO before_data;
 SELECT encode(sha256(convert_to(before_data::text,'UTF8')),'hex') INTO digest_before;
 SELECT jsonb_object_agg(codigo,capa_ejecucion) INTO before_layers FROM saly.nucleo_reglas;
 SELECT jsonb_object_agg(codigo,capa) INTO expected_layers FROM onb_capa_map;
 WITH u AS (
 UPDATE saly.nucleo_reglas r SET capa_ejecucion=a.capa FROM onb_capa_map a
 WHERE r.codigo=a.codigo AND r.estado='CANDIDATA' AND r.capa_ejecucion IS NULL
 AND EXISTS(SELECT 1 FROM saly.nucleo_regla_versiones v WHERE v.regla=r.codigo AND v.version=a.version AND v.estado='CANDIDATA' AND v.hash=a.hash)
 RETURNING r.codigo,r.capa_ejecucion
 ) SELECT jsonb_object_agg(codigo,capa_ejecucion) INTO changed FROM u;
 IF changed IS DISTINCT FROM expected_layers THEN RAISE EXCEPTION 'ONB_CAPA_UPDATED_SET_DRIFT'; END IF;
 SELECT jsonb_object_agg(codigo,capa_ejecucion) INTO after_layers FROM saly.nucleo_reglas;
 IF after_layers IS DISTINCT FROM before_layers||expected_layers THEN RAISE EXCEPTION 'ONB_CAPA_LAYER_DRIFT'; END IF;
 SELECT jsonb_build_object('saly.nucleo_reglas',(SELECT coalesce(jsonb_agg(to_jsonb(x)-'capa_ejecucion' ORDER BY codigo),'[]'::jsonb) FROM saly.nucleo_reglas x),
'saly.nucleo_regla_versiones',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY regla,version),'[]'::jsonb) FROM saly.nucleo_regla_versiones x),
'saly.nucleo_aplicaciones',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY regla,nodo),'[]'::jsonb) FROM saly.nucleo_aplicaciones x),
'saly.nucleo_regla_pruebas',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.regla,x.version,x.n),'[]'::jsonb) FROM saly.nucleo_regla_pruebas x),
'lf_ops.nucleo_reglas',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY codigo),'[]'::jsonb) FROM lf_ops.nucleo_reglas x),
'lf_ops.nucleo_regla_versiones',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY regla,version),'[]'::jsonb) FROM lf_ops.nucleo_regla_versiones x),
'lf_ops.nucleo_aplicaciones',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY regla,nodo),'[]'::jsonb) FROM lf_ops.nucleo_aplicaciones x),
'lf_ops.nucleo_regla_pruebas',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.regla,x.version,x.n),'[]'::jsonb) FROM lf_ops.nucleo_regla_pruebas x),
'lf_ops.lf_nucleo_cobertura_legada',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY legacy_id,nucleo_codigo,version_nucleo),'[]'::jsonb) FROM lf_ops.lf_nucleo_cobertura_legada x)) INTO after_data;
 SELECT encode(sha256(convert_to(after_data::text,'UTF8')),'hex') INTO digest_after;
 IF before_data IS DISTINCT FROM after_data OR digest_before IS DISTINCT FROM digest_after THEN RAISE EXCEPTION 'ONB_CAPA_CONTENT_DRIFT'; END IF;
 IF EXISTS(SELECT 1 FROM onb_capa_map a JOIN saly.nucleo_regla_versiones v ON v.regla=a.codigo AND v.version=a.version WHERE v.estado IS DISTINCT FROM 'CANDIDATA' OR v.hash IS DISTINCT FROM a.hash OR saly.nucleo_hash_paquete_v1(v.regla,v.version) IS DISTINCT FROM a.hash_paquete) THEN RAISE EXCEPTION 'ONB_CAPA_HASH_DRIFT'; END IF;
 SELECT jsonb_build_object('BACKEND',count(*) FILTER(WHERE capa_ejecucion='BACKEND'),'FRONTEND',count(*) FILTER(WHERE capa_ejecucion='FRONTEND'),'AMBOS',count(*) FILTER(WHERE capa_ejecucion='AMBOS'),'NULL',count(*) FILTER(WHERE capa_ejecucion IS NULL)) INTO counts FROM saly.nucleo_reglas WHERE codigo LIKE 'SALY-ONB-%' AND estado='CANDIDATA';
 IF counts IS DISTINCT FROM '{"BACKEND":36,"FRONTEND":0,"AMBOS":25,"NULL":0}'::jsonb OR (SELECT count(*) FROM saly.nucleo_reglas WHERE codigo LIKE 'SALY-ONB-%')<>61 THEN RAISE EXCEPTION 'ONB_CAPA_COUNT_DRIFT %',counts; END IF;
 RAISE NOTICE 'ONB_CAPA_PASS count=61 capas=% vectors=% digest_before=% digest_after=%',counts,n,digest_before,digest_after;
END $onb$;
COMMIT;
