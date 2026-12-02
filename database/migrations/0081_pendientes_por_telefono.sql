-- Auditoría 1-dic (2.1, decisión 2 del plan del 2-dic): cada teléfono reporta cuántas capturas tiene sin llegar al servidor,
-- para que Operaciones vea en el panel qué teléfonos tienen capturas atoradas (la pantalla se hará tras P1).
-- Solo conteos y fechas: sin fotos, firmas, nombres, coordenadas ni identificadores de capturas.
-- Una fila por instalación; el último reporte medido gana (un reintento atrasado no pisa uno más nuevo).
CREATE TABLE sync.pendientes_telefono (
    organizacion_id uuid NOT NULL, instalacion_id uuid NOT NULL,
    sucursal_id uuid NOT NULL, acceso_id uuid NOT NULL,
    pendientes integer NOT NULL CHECK (pendientes BETWEEN 0 AND 1000000),
    archivo_ausente integer NOT NULL CHECK (archivo_ausente >= 0),
    sin_acuse integer NOT NULL CHECK (sin_acuse >= 0),
    rechazadas integer NOT NULL CHECK (rechazadas >= 0),
    mas_antigua timestamptz,
    version_app text CHECK (length(version_app) <= 64),
    medido_en timestamptz NOT NULL,
    recibido_en timestamptz NOT NULL DEFAULT clock_timestamp(),
    PRIMARY KEY (organizacion_id, instalacion_id),
    FOREIGN KEY (organizacion_id, instalacion_id) REFERENCES seguridad.instalacion_app ON DELETE RESTRICT,
    CHECK (archivo_ausente + sin_acuse + rechazadas <= pendientes),
    CHECK ((pendientes = 0) = (mas_antigua IS NULL))
);
-- Sin políticas ni permisos directos: solo la escribe la función de abajo (SECURITY DEFINER).
ALTER TABLE sync.pendientes_telefono ENABLE ROW LEVEL SECURITY;

-- Guarda el reporte de la instalación del token (contexto vigente). False = sin contexto. 22023 = reporte inválido.
-- pendientes: capturas sin acuse del servidor; de ellas, atoradas por archivo ausente, por depender de otra sin acuse y rechazadas.
CREATE FUNCTION sync.registrar_pendientes_telefono(o uuid, a uuid, i uuid, p_pendientes integer, p_archivo_ausente integer,
    p_sin_acuse integer, p_rechazadas integer, p_mas_antigua timestamptz, p_version_app text, p_medido_en timestamptz) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog AS $$
DECLARE s uuid;
BEGIN
    IF p_pendientes IS NULL OR p_archivo_ausente IS NULL OR p_sin_acuse IS NULL OR p_rechazadas IS NULL OR p_medido_en IS NULL
       OR p_pendientes NOT BETWEEN 0 AND 1000000 OR least(p_archivo_ausente, p_sin_acuse, p_rechazadas) < 0
       OR p_archivo_ausente + p_sin_acuse + p_rechazadas > p_pendientes
       OR (p_pendientes = 0) <> (p_mas_antigua IS NULL)
       OR p_medido_en > clock_timestamp() + interval '1 day' OR p_mas_antigua > p_medido_en
       OR length(p_version_app) > 64 THEN
        RAISE EXCEPTION 'Reporte de pendientes inválido' USING ERRCODE = '22023';
    END IF;
    SELECT c.sucursal_id INTO s FROM seguridad.contexto_operador(o, a, i) c;
    IF s IS NULL THEN RETURN false; END IF;
    INSERT INTO sync.pendientes_telefono AS t (organizacion_id, instalacion_id, sucursal_id, acceso_id, pendientes, archivo_ausente, sin_acuse,
        rechazadas, mas_antigua, version_app, medido_en)
    VALUES (o, i, s, a, p_pendientes, p_archivo_ausente, p_sin_acuse, p_rechazadas, p_mas_antigua, nullif(btrim(p_version_app), ''), p_medido_en)
    ON CONFLICT (organizacion_id, instalacion_id) DO UPDATE SET sucursal_id = excluded.sucursal_id, acceso_id = excluded.acceso_id,
        pendientes = excluded.pendientes, archivo_ausente = excluded.archivo_ausente, sin_acuse = excluded.sin_acuse,
        rechazadas = excluded.rechazadas, mas_antigua = excluded.mas_antigua, version_app = excluded.version_app,
        medido_en = excluded.medido_en, recibido_en = clock_timestamp()
    WHERE t.medido_en <= excluded.medido_en;
    RETURN true;
END $$;

REVOKE ALL ON TABLE sync.pendientes_telefono FROM PUBLIC;
REVOKE ALL ON FUNCTION sync.registrar_pendientes_telefono(uuid, uuid, uuid, integer, integer, integer, integer, timestamptz, text, timestamptz) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION sync.registrar_pendientes_telefono(uuid, uuid, uuid, integer, integer, integer, integer, timestamptz, text, timestamptz) TO manifiestos_app;
