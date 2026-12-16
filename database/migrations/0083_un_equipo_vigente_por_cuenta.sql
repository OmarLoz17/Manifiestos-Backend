-- Un solo equipo vigente por cuenta (decisión 0056): aprobar un teléfono cierra la entrega de los demás de esa misma cuenta.
-- No borra nada: la entrega anterior queda con su fecha de término y sus capturas. Se parchea la definición vigente (0072 + 0079).
DO $migracion$
DECLARE d text; n text; ancla text := 'UPDATE seguridad.solicitud_equipo SET estado = ''aprobada''';
BEGIN
    d := pg_get_functiondef('seguridad.aprobar_solicitud_equipo(uuid,uuid,boolean)'::regprocedure);
    n := replace(d, ancla,
        'UPDATE seguridad.asignacion_equipo x SET hasta = greatest(clock_timestamp(), x.desde + interval ''1 millisecond'')
    WHERE x.organizacion_id = o AND x.acceso_id = s.acceso_id AND x.dispositivo_id <> d AND x.hasta IS NULL;
    ' || ancla);
    IF n = d THEN RAISE EXCEPTION 'No se encontró dónde cerrar los equipos anteriores'; END IF;
    EXECUTE n;
END
$migracion$;
