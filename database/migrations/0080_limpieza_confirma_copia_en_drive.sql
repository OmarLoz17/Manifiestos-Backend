-- Auditoría 1-dic (2.5): antes de retirar un archivo del VPS, el proceso confirma en Drive que la copia existe y que su tamaño coincide.
-- Para eso la lista de candidatos entrega también el ID de Drive. Mismo criterio de selección que 0069; solo se agrega la columna.
DROP FUNCTION sync.archivos_para_limpieza(integer, integer);

CREATE FUNCTION sync.archivos_para_limpieza(p_dias integer, p_limite integer DEFAULT 200)
RETURNS TABLE (organizacion_id uuid, sucursal_id uuid, archivo_id uuid, clave_vps text, tamano_bytes bigint, drive_id text)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog AS $$
BEGIN
    IF p_dias IS NULL OR p_dias < 7 THEN RAISE EXCEPTION 'La retención mínima es de 7 días' USING ERRCODE = '22023'; END IF;
    RETURN QUERY
    SELECT a.organizacion_id, a.sucursal_id, a.id, v.clave_externa, a.tamano_bytes, d.clave_externa
    FROM negocio.archivo a
    JOIN negocio.ubicacion_archivo v ON (v.organizacion_id, v.sucursal_id, v.archivo_id) = (a.organizacion_id, a.sucursal_id, a.id) AND v.proveedor = 'vps'
    JOIN negocio.ubicacion_archivo d ON (d.organizacion_id, d.sucursal_id, d.archivo_id) = (a.organizacion_id, a.sucursal_id, a.id) AND d.proveedor = 'drive'
        AND d.verificada_en IS NOT NULL AND d.verificada_en < clock_timestamp() - make_interval(days => p_dias)
    WHERE NOT EXISTS (SELECT 1 FROM sync.archivo_local_limpiado l WHERE (l.organizacion_id, l.sucursal_id, l.archivo_id) = (a.organizacion_id, a.sucursal_id, a.id))
    ORDER BY d.verificada_en
    LIMIT least(greatest(coalesce(p_limite, 200), 1), 1000);
END $$;

REVOKE ALL ON FUNCTION sync.archivos_para_limpieza(integer, integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION sync.archivos_para_limpieza(integer, integer) TO manifiestos_app;
