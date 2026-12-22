# Evidencia de procedencia · 22/12/2026

## Login B2B

**Verificado** · La salida de Procesos enviada en [#6483](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6483) coincide como objeto JSON con el archivo original descargado de GitHub Actions y con profile_output del paso 50 de EXEC-PROFILE-GATE2-7FB689D2E5DFD83B352253B5. Se contrastaron los tres objetos completos. Esta evidencia corresponde al RAW inicial, no a la revisión v3 ni al candidato documental de este PR.

| Origen | Lectura y SHA-256 |
|---|---|
| [Ejecución 50960401099](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50960401099/job/157321192317) | El puente entregó el candidato antes de requerir continuación. Su salida de job no acredita el cierre. El [cierre posterior](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50960581615) pertenece a la misma ejecución funcional. |
| [Archivo 17504519595](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50960401099/artifacts/17504519595) | ZIP descargado igual al digest informado por GitHub, 469c4f6ed622bcefa5901da3c20ec0367a4cec354a5b90a546c75b350d126717 |
| profile-native-output.json | 9fca46366d0785c75bd6cc8993be755bf32086e41c15b9de3ebb2d85eb01481c |
| profile-native-evidence-manifest.json | f401b82658b89dd40629a764334de1a484c84902729fd553c91ba99a77ef59f2. Identifica la ejecución y el digest del archivo anterior. |
| profile-native-validation-binding.json | 492184f94c8bb92e636047ff01fe544f61600465f97816466cfcae444f06c899. Vincula ambos hashes al esquema y validador de process_architect. |
| profile-native-validation.json | 1035c46abdd0e62fd239e67ffb7875ded2688dc70ad28af26a194f50f5014b0d. Esquema y validador ejecutados. |
| Recibos 759 y 760 | ac16f9e4c72da1b6c96c690c0a9097604cd1e8eabc0e4ba3723ee7310e9d30dc y 532596109c9d5401218120e34d597da7ae6f982829f342ad73eee746393f8c05. Ambos remiten al run OIDC 50960401099. Se recalculó cada huella sobre decision_material. Ambos indican ALLOW_WITH_UNDETERMINED. |
| Resultado en Supabase | e512bc447c054c762e41b08ab19f09a24aa1c76b4de65b2bf86ee9107b878a00. Corresponde a la representación JSONB del mismo contenido mediante private.lf_sha256_jsonb_v1. No comparar con la serialización de bytes del ZIP. |

**Pendiente GOV-037** · El archivo de validación declara provider_attested=false e independent_review_executed=false. GitHub acredita qué salida recibió el puente. No demuestra que un proveedor MODEL_RUNTIME haya generado esos bytes. Para cerrar esa afirmación se necesita un recibo verificable del proveedor original ligado a la ejecución y al SHA del RAW. No sustituirlo por una nueva generación, una marca de base o el éxito del último paso. Se conserva el dictamen #6496.

## Carga masiva · 13 revisiones

Se leyeron las 26 versiones y sus pruebas en SALY. Para las revisiones 004, 005, 007, 009, 011, 013, 015, 016, 017, 018, 023, 024 y 025 se comprobó que la versión de partida es 1 y su hash coincide con hash_anterior. Se calculó expected_hash sobre los datos legibles con el algoritmo de saly.nucleo_hash_paquete_v1. Coincidieron las 13 huellas calculadas en Python y SQL. No se invocó la función restringida ni se creó un recibo de la puerta.

1. Ordenar pruebas por n ascendente. Para cada fila concatenar n, casuistica (vacía ante nulo), entrada::text y esperado::text separados por dos puntos. Conservar el texto de PostgreSQL sin reserializarlo.
2. Unir las pruebas con barra vertical. Anteponer el hash de versión y otra barra vertical. Calcular SHA-256 de los bytes UTF-8 en hexadecimal.
3. Contrastar con Altas.json. Las 31 altas conservan versión esperada 0 y hash nulo. Si cambia la versión o una prueba, releer la propuesta antes de presentar cualquier lote. No hay permiso de envío.
