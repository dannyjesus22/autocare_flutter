import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/services/notification_service.dart';
import '../../../vehicles/domain/entities/vehiculo.dart';
import '../../../vehicles/presentation/providers/vehiculo_provider.dart';
import '../../../maintenance_types/presentation/providers/tipo_mantenimiento_provider.dart';
import '../../../maintenances/domain/entities/mantenimiento.dart';
import '../../../maintenances/presentation/providers/mantenimiento_provider.dart';
import '../providers/auth_provider.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // Evita enviar exactamente la misma alerta repetida en la misma sesión
  final Set<String> _notificacionesEnviadas = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _cargarYVerificarRecordatorios();
    });
  }

  Future<void> _cargarYVerificarRecordatorios() async {
    if (!mounted) return;
    final vehiculoProv = context.read<VehiculoProvider>();
    final mantenimientoProv = context.read<MantenimientoProvider>();
    final tipoProv = context.read<TipoMantenimientoProvider>();

    await Future.wait([
      vehiculoProv.cargarVehiculos(),
      mantenimientoProv.cargarMantenimientos(),
      tipoProv.cargarTiposMantenimiento(),
    ]);

    if (!mounted) return;
    await _evaluarAlertasYNotificar();
  }

  Future<void> _evaluarAlertasYNotificar() async {
    final vehiculos = context.read<VehiculoProvider>().vehiculos;
    final mantenimientos =
        context.read<MantenimientoProvider>().mantenimientos;
    final tipos =
        context.read<TipoMantenimientoProvider>().tiposMantenimiento;

    final activos = mantenimientos
        .where((m) => m.recordatorioActivo && m.proximoKilometraje != null)
        .toList();

    for (final m in activos) {
      final idxV = vehiculos.indexWhere((v) => v.id == m.vehiculoId);
      if (idxV == -1) continue;

      final vehiculo = vehiculos[idxV];
      final kmActual = vehiculo.kilometraje ?? 0;
      final kmObjetivo = m.proximoKilometraje!;
      final kmRestantes = kmObjetivo - kmActual;

      final idxT = tipos.indexWhere((t) => t.id == m.tipoMantenimientoId);
      final nombreTipo =
          idxT != -1 ? tipos[idxT].nombre : 'Mantenimiento preventivo';

      // Clave única según el estado para notificar si entra en <= 100 km o si se vence
      if (kmRestantes <= 0) {
        final clave = '${m.id}_vencido';
        if (!_notificacionesEnviadas.contains(clave)) {
          _notificacionesEnviadas.add(clave);
          await NotificationService.instance.mostrarNotificacionMantenimiento(
            id: m.id.hashCode,
            titulo: '⚠️ Mantenimiento pendiente: $nombreTipo',
            cuerpo:
                '${vehiculo.marca} ${vehiculo.modelo} (${vehiculo.placa}) alcanzó los $kmActual km (programado: $kmObjetivo km).',
          );
        }
      } else if (kmRestantes <= 100) {
        final clave = '${m.id}_proximo';
        if (!_notificacionesEnviadas.contains(clave)) {
          _notificacionesEnviadas.add(clave);
          await NotificationService.instance.mostrarNotificacionMantenimiento(
            id: m.id.hashCode,
            titulo: '🔔 Mantenimiento próximo: $nombreTipo',
            cuerpo:
                'Faltan $kmRestantes km para ${vehiculo.marca} ${vehiculo.modelo} (a los $kmObjetivo km).',
          );
        }
      }
    }
  }

  Future<void> _mostrarDialogoKilometrajeDiario(
    BuildContext context,
    List<Vehiculo> vehiculos,
  ) async {
    if (vehiculos.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Primero debes registrar un vehículo.'),
        ),
      );
      return;
    }

    String vehiculoIdSeleccionado = vehiculos.first.id;
    final kmRecorridosCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool guardando = false;

    await showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (modalContext, setModalState) {
            final vehiculoActual = vehiculos
                .firstWhere((v) => v.id == vehiculoIdSeleccionado);
            final kmBase = vehiculoActual.kilometraje ?? 0;
            final kmSumar = int.tryParse(kmRecorridosCtrl.text.trim()) ?? 0;

            return AlertDialog(
              title: const Row(
                children: [
                  Icon(Icons.add_road, color: Colors.blue),
                  SizedBox(width: 8),
                  Expanded(child: Text('Kilómetros del día')),
                ],
              ),
              content: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: vehiculoIdSeleccionado,
                      decoration: const InputDecoration(
                        labelText: 'Vehículo',
                        border: OutlineInputBorder(),
                      ),
                      items: vehiculos.map((v) {
                        return DropdownMenuItem(
                          value: v.id,
                          child: Text('${v.marca} ${v.modelo} (${v.placa})'),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setModalState(() {
                            vehiculoIdSeleccionado = val;
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Kilometraje actual: $kmBase km',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: kmRecorridosCtrl,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setModalState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Km recorridos hoy',
                        hintText: 'Ej: 45',
                        prefixIcon: Icon(Icons.speed),
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) {
                        final n = int.tryParse(value?.trim() ?? '');
                        if (n == null || n <= 0) {
                          return 'Ingresa un valor mayor a 0';
                        }
                        return null;
                      },
                    ),
                    if (kmSumar > 0) ...[
                      const SizedBox(height: 10),
                      Text(
                        'Nuevo total: ${kmBase + kmSumar} km',
                        style: TextStyle(
                          color: Colors.green.shade800,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed:
                      guardando ? null : () => Navigator.pop(dialogContext),
                  child: const Text('Cancelar'),
                ),
                ElevatedButton(
                  onPressed: guardando
                      ? null
                      : () async {
                          if (!formKey.currentState!.validate()) return;

                          // Capturamos las referencias antes del await
                          final vehiculoProv =
                              context.read<VehiculoProvider>();
                          final messenger = ScaffoldMessenger.of(context);
                          final navigator = Navigator.of(dialogContext);

                          setModalState(() => guardando = true);
                          try {
                            final kmExtra =
                                int.parse(kmRecorridosCtrl.text.trim());
                            final nuevoTotal = kmBase + kmExtra;

                            await vehiculoProv.actualizarVehiculo(
                              Vehiculo(
                                id: vehiculoActual.id,
                                usuarioId: vehiculoActual.usuarioId,
                                marca: vehiculoActual.marca,
                                modelo: vehiculoActual.modelo,
                                anio: vehiculoActual.anio,
                                placa: vehiculoActual.placa,
                                kilometraje: nuevoTotal,
                              ),
                            );

                            if (!mounted) return;
                            navigator.pop();

                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Kilometraje actualizado a $nuevoTotal km.',
                                ),
                                backgroundColor: Colors.green,
                              ),
                            );

                            // Comprobar si algún mantenimiento entró en <= 100 km o venció
                            await _evaluarAlertasYNotificar();
                          } catch (e) {
                            if (modalContext.mounted) {
                              setModalState(() => guardando = false);
                            }
                            if (!mounted) return;
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text('Error al actualizar: $e'),
                                backgroundColor: Colors.red,
                              ),
                            );
                          }
                        },
                  child: guardando
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Sumar km'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final usuario = context.watch<AuthProvider>().usuario;
    final vehiculoProvider = context.watch<VehiculoProvider>();
    final mantenimientoProvider = context.watch<MantenimientoProvider>();
    final tipoProvider = context.watch<TipoMantenimientoProvider>();

    final recordatoriosActivos = mantenimientoProvider.mantenimientos
        .where((m) => m.recordatorioActivo && m.proximoKilometraje != null)
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('AutoCare'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Actualizar datos',
            onPressed: _cargarYVerificarRecordatorios,
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Cerrar sesión',
            onPressed: () async {
              await context.read<AuthProvider>().cerrarSesion();
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _cargarYVerificarRecordatorios,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(
                Icons.directions_car,
                size: 72,
                color: Colors.blue,
              ),
              const SizedBox(height: 12),
              const Text(
                '¡Bienvenido a AutoCare!',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                usuario?.email ?? 'Usuario',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),

              // BOTÓN DESTACADO: REGISTRAR RECORRIDO DIARIO
              ElevatedButton.icon(
                onPressed: () => _mostrarDialogoKilometrajeDiario(
                  context,
                  vehiculoProvider.vehiculos,
                ),
                icon: const Icon(Icons.add_road),
                label: const Text('Registrar kilómetros recorridos hoy'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue.shade700,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
              ),
              const SizedBox(height: 20),

              // SECCIÓN DE RECORDATORIOS PREVENTIVOS
              _construirSeccionRecordatorios(
                recordatoriosActivos,
                vehiculoProvider.vehiculos,
                tipoProvider.tiposMantenimiento,
              ),
              const SizedBox(height: 24),

              // TIPOS DE MANTENIMIENTO
              ElevatedButton.icon(
                onPressed: () {
                  context.push('/tipos-mantenimiento');
                },
                icon: const Icon(Icons.build),
                label: const Text('Ver tipos de mantenimiento'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
              ),
              const SizedBox(height: 15),

              // LISTA DE VEHÍCULOS
              ElevatedButton.icon(
                onPressed: () async {
                  await context.push('/vehiculos');
                  _cargarYVerificarRecordatorios();
                },
                icon: const Icon(Icons.directions_car),
                label: const Text('Mis vehículos'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
              ),
              const SizedBox(height: 15),

              // REGISTRAR VEHÍCULO
              ElevatedButton.icon(
                onPressed: () async {
                  await context.push('/registrar-vehiculo');
                  _cargarYVerificarRecordatorios();
                },
                icon: const Icon(Icons.add_circle_outline),
                label: const Text('Registrar vehículo'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
              ),
              const SizedBox(height: 15),

              // HISTORIAL DE MANTENIMIENTOS
              ElevatedButton.icon(
                onPressed: () async {
                  await context.push('/mantenimientos');
                  _cargarYVerificarRecordatorios();
                },
                icon: const Icon(Icons.history),
                label: const Text('Historial de mantenimientos'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _construirSeccionRecordatorios(
    List<Mantenimiento> recordatorios,
    List<Vehiculo> vehiculos,
    List<dynamic> tipos,
  ) {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.notifications_active, color: Colors.blue),
                SizedBox(width: 8),
                Text(
                  'Próximos mantenimientos',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const Divider(height: 20),
            if (recordatorios.isEmpty)
              const Text(
                'No tienes recordatorios activos. Al registrar un mantenimiento indica cada cuántos km debe repetirse.',
                style: TextStyle(color: Colors.black54),
              )
            else
              ...recordatorios.map((m) {
                final idxV = vehiculos.indexWhere((v) => v.id == m.vehiculoId);
                final vehiculo = idxV != -1 ? vehiculos[idxV] : null;
                final kmActual = vehiculo?.kilometraje ?? 0;
                final kmObjetivo = m.proximoKilometraje!;
                final restantes = kmObjetivo - kmActual;

                final idxT =
                    tipos.indexWhere((t) => t.id == m.tipoMantenimientoId);
                final nombreTipo =
                    idxT != -1 ? tipos[idxT].nombre : 'Mantenimiento';

                Color colorEstado;
                String textoEstado;
                IconData iconoEstado;

                if (restantes <= 0) {
                  colorEstado = Colors.red;
                  textoEstado =
                      'PENDIENTE / VENCIDO (excedido por ${restantes.abs()} km)';
                  iconoEstado = Icons.warning_amber_rounded;
                } else if (restantes <= 100) {
                  colorEstado = Colors.orange.shade800;
                  textoEstado = 'PRÓXIMO (faltan $restantes km)';
                  iconoEstado = Icons.notification_important;
                } else {
                  colorEstado = Colors.green.shade700;
                  textoEstado = 'Al día (faltan $restantes km)';
                  iconoEstado = Icons.check_circle_outline;
                }

                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colorEstado.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: colorEstado.withValues(alpha: 0.4)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(iconoEstado, color: colorEstado, size: 20),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '$nombreTipo - ${vehiculo != null ? "${vehiculo.marca} ${vehiculo.modelo}" : "Vehículo"}',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Actual: $kmActual km  |  Próximo: $kmObjetivo km',
                        style: const TextStyle(fontSize: 13),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        textoEstado,
                        style: TextStyle(
                          color: colorEstado,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}