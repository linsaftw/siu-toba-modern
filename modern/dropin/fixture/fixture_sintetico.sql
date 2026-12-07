-- Fixture sintetico de la prueba drop-in (no contiene datos reales).
-- Se aplica DESPUES del DDL del baseline (pgsql_a*/pgsql_t*) y crea datos, secuencias,
-- constraints, indices y permisos que el fingerprint compara antes/despues del reemplazo.
BEGIN;

CREATE TABLE fixture_sintetico_expediente (
    id          serial PRIMARY KEY,
    codigo      varchar(20) NOT NULL UNIQUE,
    descripcion varchar(200) NOT NULL,
    monto       numeric(12,2) NOT NULL CHECK (monto >= 0),
    estado      varchar(10) NOT NULL DEFAULT 'abierto' CHECK (estado IN ('abierto','cerrado'))
);
CREATE INDEX fixture_sintetico_expediente_estado_idx ON fixture_sintetico_expediente (estado);

CREATE TABLE fixture_sintetico_movimiento (
    id            bigserial PRIMARY KEY,
    expediente_id integer NOT NULL REFERENCES fixture_sintetico_expediente(id),
    tipo          varchar(10) NOT NULL,
    importe       numeric(12,2) NOT NULL
);

INSERT INTO fixture_sintetico_expediente (codigo, descripcion, monto, estado) VALUES
    ('EXP-0001', 'Expediente sintetico uno', 1500.00, 'abierto'),
    ('EXP-0002', 'Expediente sintetico dos', 320.50, 'cerrado'),
    ('EXP-0003', 'Expediente sintetico tres', 0.00, 'abierto');

INSERT INTO fixture_sintetico_movimiento (expediente_id, tipo, importe) VALUES
    (1, 'alta', 1500.00),
    (2, 'alta', 320.50),
    (2, 'baja', -320.50),
    (3, 'alta', 0.00);

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'toba_dropin_lectura') THEN
        CREATE ROLE toba_dropin_lectura NOLOGIN;
    END IF;
END$$;
GRANT SELECT ON fixture_sintetico_expediente, fixture_sintetico_movimiento TO toba_dropin_lectura;

COMMIT;
