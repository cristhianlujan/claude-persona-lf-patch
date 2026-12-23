-- Registra solo la autoridad del retiro de las 5 reglas de publicidad. No toca reglas.
INSERT INTO saly.nucleo_autoridades(codigo,tipo,descripcion)
VALUES ('P5-RETIRO-SIN-PERFILES-20261222','DECISION_DUENO',
 'Dueño 22/12/2026 18:49 Lima: «Retira. No pertenece a ningún lado.» Retiro de SALY-P5-001, 002, 004, 005 y 006, publicadas sin que las trabajaran los perfiles del arnés.')
ON CONFLICT (codigo) DO NOTHING;
