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
  final Set<String> _notificacionesEnviadas = {};
  String? _vehiculoSeleccionadoId;

  static const Color _colorTarjetaOscura = Color(0xFF0F1B2D);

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

    if (vehiculoProv.vehiculos.isNotEmpty) {
      final existe = vehiculoProv.vehiculos
          .any((v) => v.id == _vehiculoSeleccionadoId);
      if (!existe) {
        setState(() {
          _vehiculoSeleccionadoId = vehiculoProv.vehiculos.first.id;
        });
      }
    } else {
      setState(() {
        _vehiculoSeleccionadoId = null;
      });
    }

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

    String vehiculoIdDialogo =
        _vehiculoSeleccionadoId ?? vehiculos.first.id;
    final kmRecorridosCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool guardando = false;

    await showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (modalContext, setModalState) {
            final vehiculoActual =
                vehiculos.firstWhere((v) => v.id == vehiculoIdDialogo);
            final kmBase = vehiculoActual.kilometraje ?? 0;
            final kmSumar = int.tryParse(kmRecorridosCtrl.text.trim()) ?? 0;

            return AlertDialog(
              title: const Row(
                children: [
                  Icon(Icons.speed, color: Colors.blue),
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
                      initialValue: vehiculoIdDialogo,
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
                            vehiculoIdDialogo = val;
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
                        prefixIcon: Icon(Icons.add_road),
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
                            setState(() {
                              _vehiculoSeleccionadoId = vehiculoActual.id;
                            });
                            navigator.pop();

                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Kilometraje actualizado a $nuevoTotal km.',
                                ),
                                backgroundColor: Colors.green,
                              ),
                            );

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
    final vehiculoProvider = context.watch<VehiculoProvider>();
    final mantenimientoProvider = context.watch<MantenimientoProvider>();
    final tipoProvider = context.watch<TipoMantenimientoProvider>();

    final vehiculos = vehiculoProvider.vehiculos;
    Vehiculo? vehiculoActivo;
    if (vehiculos.isNotEmpty) {
      final idx = vehiculos.indexWhere((v) => v.id == _vehiculoSeleccionadoId);
      vehiculoActivo = idx != -1 ? vehiculos[idx] : vehiculos.first;
    }

    // Filtra los recordatorios activos del vehículo seleccionado
    final recordatoriosActivos = mantenimientoProvider.mantenimientos.where((m) {
      final cumpleRecordatorio =
          m.recordatorioActivo && m.proximoKilometraje != null;
      if (!cumpleRecordatorio) return false;
      if (vehiculoActivo == null) return true;
      return m.vehiculoId == vehiculoActivo.id;
    }).toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF6F8FB),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _cargarYVerificarRecordatorios,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. ENCABEZADO ESTILO AUTOCARE
                _construirEncabezado(context),
                const SizedBox(height: 24),

                // 2. SECCIÓN "MI VEHÍCULO" + TARJETA OSCURA
                _construirSeccionVehiculo(context, vehiculos, vehiculoActivo),
                const SizedBox(height: 24),

                // 3. SECCIÓN "PRÓXIMOS MANTENIMIENTOS" (ESTILO ACTUAL CONSERVADO)
                const Text(
                  'Próximos mantenimientos',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF111827),
                  ),
                ),
                const SizedBox(height: 12),
                _construirSeccionRecordatorios(
                  recordatoriosActivos,
                  vehiculos,
                  tipoProvider.tiposMantenimiento,
                ),
                const SizedBox(height: 24),

                // 4. SECCIÓN "ACCESOS RÁPIDOS" (CUADRÍCULA 2x2)
                const Text(
                  'Accesos rápidos',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF111827),
                  ),
                ),
                const SizedBox(height: 12),
                _construirAccesosRapidos(context, vehiculos),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _construirEncabezado(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Bienvenido a',
                style: TextStyle(
                  fontSize: 15,
                  color: Colors.grey.shade600,
                ),
              ),
              const Text(
                'AutoCare',
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF111827),
                  height: 1.1,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Tu vehículo, siempre al día.',
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.grey.shade600,
                ),
              ),
            ],
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.refresh, size: 22),
                  tooltip: 'Actualizar datos',
                  onPressed: _cargarYVerificarRecordatorios,
                ),
                IconButton(
                  icon: const Icon(Icons.logout, size: 22),
                  tooltip: 'Cerrar sesión',
                  onPressed: () async {
                    await context.read<AuthProvider>().cerrarSesion();
                  },
                ),
              ],
            ),
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: _colorTarjetaOscura,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(
                Icons.directions_car,
                color: Colors.white,
                size: 28,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _construirSeccionVehiculo(
    BuildContext context,
    List<Vehiculo> vehiculos,
    Vehiculo? vehiculoActivo,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Mi vehículo',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Color(0xFF111827),
              ),
            ),
            TextButton.icon(
              onPressed: () async {
                await context.push('/registrar-vehiculo');
                _cargarYVerificarRecordatorios();
              },
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Nuevo vehículo'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (vehiculos.isEmpty || vehiculoActivo == null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: _colorTarjetaOscura,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Aún no tienes vehículos',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Registra tu primer vehículo para llevar el control de kilometraje y mantenimientos.',
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  onPressed: () async {
                    await context.push('/registrar-vehiculo');
                    _cargarYVerificarRecordatorios();
                  },
                  icon: const Icon(Icons.add_circle_outline),
                  label: const Text('Registrar vehículo'),
                ),
              ],
            ),
          )
        else ...[
          // DROPDOWN DE SELECCIÓN DE VEHÍCULO
          DropdownButtonFormField<String>(
            key: ValueKey(vehiculoActivo.id),
            initialValue: vehiculoActivo.id,
            decoration: InputDecoration(
              labelText: 'Vehículo seleccionado',
              filled: true,
              fillColor: Colors.white,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: Colors.blue.shade400, width: 1.5),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: Colors.blue.shade700, width: 2),
              ),
            ),
            items: vehiculos.map((v) {
              return DropdownMenuItem(
                value: v.id,
                child: Text('${v.marca} ${v.modelo}'),
              );
            }).toList(),
            onChanged: (val) {
              if (val != null) {
                setState(() {
                  _vehiculoSeleccionadoId = val;
                });
              }
            },
          ),
          const SizedBox(height: 16),

          // TARJETA OSCURA DE VEHÍCULO ACTIVO
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: _colorTarjetaOscura,
              borderRadius: BorderRadius.circular(22),
              boxShadow: [
                BoxShadow(
                  color: _colorTarjetaOscura.withValues(alpha: 0.25),
                  blurRadius: 12,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'VEHÍCULO ACTIVO',
                      style: TextStyle(
                        color: Colors.blueGrey.shade200,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1.1,
                      ),
                    ),
                    Icon(
                      Icons.directions_car,
                      color: Colors.blue.shade400,
                      size: 26,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '${vehiculoActivo.marca} ${vehiculoActivo.modelo}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${vehiculoActivo.anio} • Placa: ${vehiculoActivo.placa}',
                  style: TextStyle(
                    color: Colors.blueGrey.shade200,
                    fontSize: 14,
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Divider(color: Colors.white12, height: 1),
                ),
                Text(
                  'KILOMETRAJE ACTUAL',
                  style: TextStyle(
                    color: Colors.blueGrey.shade200,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.1,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${vehiculoActivo.kilometraje ?? 0} km',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _construirSeccionRecordatorios(
    List<Mantenimiento> recordatorios,
    List<Vehiculo> vehiculos,
    List<dynamic> tipos,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.notifications_active, color: Colors.blue),
              SizedBox(width: 8),
              Text(
                'Recordatorios activos',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const Divider(height: 20),
          if (recordatorios.isEmpty)
            const Text(
              'No hay recordatorios activos para este vehículo. Al registrar un mantenimiento indica cada cuántos km debe repetirse.',
              style: TextStyle(color: Colors.black54, fontSize: 13),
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
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: colorEstado.withValues(alpha: 0.4),
                  ),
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
    );
  }

  Widget _construirAccesosRapidos(
    BuildContext context,
    List<Vehiculo> vehiculos,
  ) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _tarjetaAccesoRapido(
                icono: Icons.speed,
                titulo: 'Kilometraje',
                onTap: () =>
                    _mostrarDialogoKilometrajeDiario(context, vehiculos),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: _tarjetaAccesoRapido(
                icono: Icons.build,
                titulo: 'Mantenimientos',
                onTap: () async {
                  await context.push('/mantenimientos');
                  _cargarYVerificarRecordatorios();
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _tarjetaAccesoRapido(
                icono: Icons.directions_car,
                titulo: 'Mis vehículos',
                onTap: () async {
                  await context.push('/vehiculos');
                  _cargarYVerificarRecordatorios();
                },
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: _tarjetaAccesoRapido(
                icono: Icons.settings,
                titulo: 'Tipos de servicio',
                onTap: () {
                  context.push('/tipos-mantenimiento');
                },
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _tarjetaAccesoRapido({
    required IconData icono,
    required String titulo,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icono, color: Colors.blue.shade600, size: 28),
              const SizedBox(height: 16),
              Text(
                titulo,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF1F2937),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}