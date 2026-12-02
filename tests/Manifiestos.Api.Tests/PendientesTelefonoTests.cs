using System.Net;
using System.Net.Http.Json;

namespace Manifiestos.Api.Tests;

/// <summary>Auditoría 1-dic (2.1): el teléfono reporta solo conteos de lo que no ha llegado; el último medido gana. Datos ficticios.</summary>
public sealed partial class SanitariosMovilTests
{
    [Fact]
    public async Task El_telefono_reporta_sus_pendientes_por_instalacion_y_un_reporte_atrasado_no_pisa_al_nuevo()
    {
        var s = await SesionAsync();
        var ahora = DateTimeOffset.UtcNow;
        var fila = $"SELECT concat_ws('|', pendientes, archivo_ausente, sin_acuse, rechazadas, version_app) FROM sync.pendientes_telefono WHERE instalacion_id = '{s.Yo.Operador.InstalacionId}'";

        var nuevo = new { pendientes = 5, archivoAusente = 1, sinAcuse = 2, rechazadas = 1, masAntigua = ahora.AddHours(-3), versionApp = "13", medidoEn = ahora };
        Assert.Equal(HttpStatusCode.NoContent, (await s.Http.PutAsJsonAsync("/api/movil/pendientes", nuevo)).StatusCode);
        Assert.Equal(HttpStatusCode.NoContent, (await s.Http.PutAsJsonAsync("/api/movil/pendientes", nuevo)).StatusCode);   // reintento idéntico
        Assert.Equal("5|1|2|1|13", await bd.ConsultarAsync(fila));
        Assert.Equal($"{s.Yo.Operador.SucursalId}|{s.Yo.Operador.AccesoId}",
            await bd.ConsultarAsync($"SELECT concat_ws('|', sucursal_id, acceso_id) FROM sync.pendientes_telefono WHERE instalacion_id = '{s.Yo.Operador.InstalacionId}'"));

        // Un envío atrasado (medido antes) llega después: no pisa al más nuevo.
        var viejo = new { pendientes = 9, archivoAusente = 0, sinAcuse = 0, rechazadas = 0, masAntigua = ahora.AddHours(-5), versionApp = "13", medidoEn = ahora.AddMinutes(-10) };
        Assert.Equal(HttpStatusCode.NoContent, (await s.Http.PutAsJsonAsync("/api/movil/pendientes", viejo)).StatusCode);
        Assert.Equal("5|1|2|1|13", await bd.ConsultarAsync(fila));

        // Todo llegó: cero pendientes y sin «más antigua».
        Assert.Equal(HttpStatusCode.NoContent, (await s.Http.PutAsJsonAsync("/api/movil/pendientes",
            new { pendientes = 0, archivoAusente = 0, sinAcuse = 0, rechazadas = 0, masAntigua = (DateTimeOffset?)null, versionApp = "13", medidoEn = ahora.AddMinutes(1) })).StatusCode);
        Assert.Equal("0|0|0|0|13", await bd.ConsultarAsync(fila));
        Assert.Equal("1", await bd.ConsultarAsync($"SELECT count(*) FROM sync.pendientes_telefono WHERE instalacion_id = '{s.Yo.Operador.InstalacionId}'"));

        // Reportes incoherentes: 400 y no cambian nada.
        foreach (var malo in new object[] {
            new { pendientes = 1, archivoAusente = 2, sinAcuse = 0, rechazadas = 0, masAntigua = ahora, versionApp = "13", medidoEn = ahora.AddMinutes(2) },   // atoradas > pendientes
            new { pendientes = 2, archivoAusente = 0, sinAcuse = 0, rechazadas = 0, masAntigua = (DateTimeOffset?)null, versionApp = "13", medidoEn = ahora.AddMinutes(2) },   // pendientes sin fecha
            new { pendientes = -1, archivoAusente = 0, sinAcuse = 0, rechazadas = 0, masAntigua = (DateTimeOffset?)null, versionApp = "13", medidoEn = ahora.AddMinutes(2) },
        })
            Assert.Equal(HttpStatusCode.BadRequest, (await s.Http.PutAsJsonAsync("/api/movil/pendientes", malo)).StatusCode);
        Assert.Equal("0|0|0|0|13", await bd.ConsultarAsync(fila));

        // Sin token no se acepta.
        Assert.Equal(HttpStatusCode.Unauthorized, (await _api.NuevoNavegador().PutAsJsonAsync("/api/movil/pendientes", nuevo)).StatusCode);
    }
}
