import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../vehicles/domain/entities/vehiculo.dart';
import '../../../vehicles/presentation/providers/vehiculo_provider.dart';
import '../../../maintenance_types/domain/entities/tipo_mantenimiento.dart';
import '../../../maintenance_types/presentation/providers/tipo_mantenimiento_provider.dart';

import '../../domain/entities/mantenimiento.dart';
import '../providers/mantenimiento_provider.dart';

class PantallaRegistrarMantenimiento extends StatefulWidget {
  final Mantenimiento? mantenimiento;

  const PantallaRegistrarMantenimiento({
    super.key,
    this.mantenimiento,
  });

  @override
  State<PantallaRegistrarMantenimiento> createState() =>
      _PantallaRegistrarMantenimientoState();
}

class _PantallaRegistrarMantenimientoState
    extends State<PantallaRegistrarMantenimiento> {
  final _formulario = GlobalKey<FormState>();

  final _kilometrajeControlador = TextEditingController();
  final _intervaloControlador = TextEditingController();
  final _costoControlador = TextEditingController();
  final _observacionesControlador = TextEditingController();

  String? _vehiculoSeleccionado;
  String? _tipoSeleccionado;

  late DateTime _fechaMantenimiento;

  bool _guardando = false;

  static const Color _colorAzulHeader = Color(0xFF083B7A);
  static const Color _colorTarjetaVehiculo = Color(0xFFEEF4FB);
  static const Color _colorIconoFondo = Color(0xFFF1F4F9);

  bool get _estaEditando => widget.mantenimiento != null;

  int? get _proximoKmCalculado {
    final kmActual = int.tryParse(_kilometrajeControlador.text.trim());
    final intervalo = int.tryParse(_intervaloControlador.text.trim());
    if (kmActual != null && intervalo != null && intervalo > 0) {
      return kmActual + intervalo;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();

    final mantenimiento = widget.mantenimiento;

    _fechaMantenimiento =
        mantenimiento?.fechaMantenimiento ?? DateTime.now();

    if (mantenimiento != null) {
      _vehiculoSeleccionado = mantenimiento.vehiculoId;
      _tipoSeleccionado = mantenimiento.tipoMantenimientoId;

      _kilometrajeControlador.text =
          mantenimiento.kilometraje.toString();

      if (mantenimiento.intervaloKm != null) {
        _intervaloControlador.text =
            mantenimiento.intervaloKm.toString();
      }

      if (mantenimiento.costo > 0) {
        _costoControlador.text =
            mantenimiento.costo.toStringAsFixed(2);
      }

      _observacionesControlador.text =
          mantenimiento.observaciones ?? '';
    }

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final vehiculoProv = context.read<VehiculoProvider>();
      final tipoProv = context.read<TipoMantenimientoProvider>();

      await Future.wait([
        vehiculoProv.cargarVehiculos(),
        tipoProv.cargarTiposMantenimiento(),
      ]);

      if (!mounted) return;
      // Si es nuevo registro y hay vehículos, preselecciona el primero y carga su km
      if (!_estaEditando &&
          _vehiculoSeleccionado == null &&
          vehiculoProv.vehiculos.isNotEmpty) {
        final primero = vehiculoProv.vehiculos.first;
        setState(() {
          _vehiculoSeleccionado = primero.id;
          if (primero.kilometraje != null) {
            _kilometrajeControlador.text = primero.kilometraje.toString();
          }
        });
      }
    });
  }

  @override
  void dispose() {
    _kilometrajeControlador.dispose();
    _intervaloControlador.dispose();
    _costoControlador.dispose();
    _observacionesControlador.dispose();
    super.dispose();
  }

  Future<void> _seleccionarFecha() async {
    final fecha = await showDatePicker(
      context: context,
      initialDate: _fechaMantenimiento,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );

    if (fecha != null && mounted) {
      setState(() {
        _fechaMantenimiento = fecha;
      });
    }
  }

  Future<void> _guardarMantenimiento() async {
    if (!_formulario.currentState!.validate()) {
      return;
    }

    if (_vehiculoSeleccionado == null || _tipoSeleccionado == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Selecciona un vehículo y un tipo de mantenimiento.',
          ),
        ),
      );
      return;
    }

    setState(() {
      _guardando = true;
    });

    final mantenimientoOriginal = widget.mantenimiento;
    final kmIngresado = int.parse(_kilometrajeControlador.text.trim());
    final intervaloTexto = _intervaloControlador.text.trim();
    final intervalo =
        intervaloTexto.isEmpty ? null : int.tryParse(intervaloTexto);
    final proximoKm = (intervalo != null && intervalo > 0)
        ? kmIngresado + intervalo
        : null;

    final costoTexto = _costoControlador.text.trim();
    final costoValor =
        costoTexto.isEmpty ? 0.0 : double.parse(costoTexto);

    final mantenimiento = Mantenimiento(
      id: mantenimientoOriginal?.id ?? '',
      vehiculoId: _vehiculoSeleccionado!,
      tipoMantenimientoId: _tipoSeleccionado!,
      usuarioId: mantenimientoOriginal?.usuarioId ?? '',
      fechaMantenimiento: _fechaMantenimiento,
      kilometraje: kmIngresado,
      costo: costoValor,
      observaciones:
          _observacionesControlador.text.trim().isEmpty
              ? null
              : _observacionesControlador.text.trim(),
      fechaCreacion:
          mantenimientoOriginal?.fechaCreacion ?? DateTime.now(),
      intervaloKm: (intervalo != null && intervalo > 0) ? intervalo : null,
      proximoKilometraje: proximoKm,
      recordatorioActivo: proximoKm != null,
    );

    try {
      final proveedor = context.read<MantenimientoProvider>();
      final vehiculoProvider = context.read<VehiculoProvider>();

      if (_estaEditando) {
        await proveedor.actualizarMantenimiento(mantenimiento);
      } else {
        await proveedor.registrarMantenimiento(mantenimiento);
      }

      // Si el kilometraje del mantenimiento supera el registrado en el vehículo,
      // actualizamos el odómetro del vehículo para mantener coherencia.
      final idxVehiculo = vehiculoProvider.vehiculos
          .indexWhere((v) => v.id == _vehiculoSeleccionado);
      if (idxVehiculo != -1) {
        final vehiculo = vehiculoProvider.vehiculos[idxVehiculo];
        final kmVehiculoActual = vehiculo.kilometraje ?? 0;
        if (kmIngresado > kmVehiculoActual) {
          await vehiculoProvider.actualizarVehiculo(
            Vehiculo(
              id: vehiculo.id,
              usuarioId: vehiculo.usuarioId,
              marca: vehiculo.marca,
              modelo: vehiculo.modelo,
              anio: vehiculo.anio,
              placa: vehiculo.placa,
              kilometraje: kmIngresado,
            ),
          );
        }
      }

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _estaEditando
                ? 'Mantenimiento actualizado correctamente.'
                : 'Mantenimiento registrado correctamente.',
          ),
          backgroundColor: Colors.green,
        ),
      );

      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'No se pudo guardar el mantenimiento: $e',
          ),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _guardando = false;
        });
      }
    }
  }

  InputDecoration _decoracionCampo({
    required String label,
    String? hint,
    String? suffixText,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      suffixText: suffixText,
      suffixStyle: const TextStyle(
        fontWeight: FontWeight.w600,
        color: Color(0xFF4B5563),
      ),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: Colors.white,
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _colorAzulHeader, width: 1.8),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Colors.red),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Colors.red, width: 1.8),
      ),
    );
  }

  Widget _filaConIcono({
    required IconData icono,
    required Color colorIcono,
    required Widget campo,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 46,
            height: 46,
            margin: const EdgeInsets.only(top: 4),
            decoration: BoxDecoration(
              color: _colorIconoFondo,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              icono,
              color: colorIcono,
              size: 24,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(child: campo),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vehiculoProvider = context.watch<VehiculoProvider>();
    final tipoProvider = context.watch<TipoMantenimientoProvider>();

    return Scaffold(
      backgroundColor: _colorAzulHeader,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // ENCABEZADO AZUL SUPERIOR
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 12, 20, 22),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(
                      Icons.arrow_back,
                      color: Colors.white,
                      size: 26,
                    ),
                    onPressed: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _estaEditando
                              ? 'Editar mantenimiento'
                              : 'Registrar mantenimiento',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Agrega la información del mantenimiento',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // CUERPO BLANCO CON BORDES REDONDEADOS ARRIBA
            Expanded(
              child: Container(
                width: double.infinity,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(28),
                  ),
                ),
                child: (vehiculoProvider.cargando || tipoProvider.cargando)
                    ? const Center(
                        child: CircularProgressIndicator(),
                      )
                    : (vehiculoProvider.error != null ||
                            tipoProvider.error != null)
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.error_outline,
                                    size: 48,
                                    color: Colors.red,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    vehiculoProvider.error ??
                                        tipoProvider.error!,
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 12),
                                  ElevatedButton(
                                    onPressed: () {
                                      vehiculoProvider.cargarVehiculos();
                                      tipoProvider
                                          .cargarTiposMantenimiento();
                                    },
                                    child: const Text('Reintentar'),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : vehiculoProvider.vehiculos.isEmpty
                            ? const Center(
                                child: Padding(
                                  padding: EdgeInsets.all(24),
                                  child: Text(
                                    'Primero debes registrar un vehículo.',
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              )
                            : tipoProvider.tiposMantenimiento.isEmpty
                                ? const Center(
                                    child: Text(
                                      'No hay tipos de mantenimiento disponibles.',
                                    ),
                                  )
                                : _construirFormulario(
                                    vehiculoProvider.vehiculos,
                                    tipoProvider.tiposMantenimiento,
                                  ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _construirFormulario(
    List<Vehiculo> vehiculos,
    List<TipoMantenimiento> tipos,
  ) {
    final proximoKm = _proximoKmCalculado;

    Vehiculo? vehiculoActivo;
    if (_vehiculoSeleccionado != null) {
      final idx =
          vehiculos.indexWhere((v) => v.id == _vehiculoSeleccionado);
      if (idx != -1) {
        vehiculoActivo = vehiculos[idx];
      }
    }

    final fechaFormateada =
        '${_fechaMantenimiento.day.toString().padLeft(2, '0')}/'
        '${_fechaMantenimiento.month.toString().padLeft(2, '0')}/'
        '${_fechaMantenimiento.year}';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
      child: Form(
        key: _formulario,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Selecciona el vehículo',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Color(0xFF111827),
              ),
            ),
            const SizedBox(height: 14),

            // DROPDOWN DE VEHÍCULO
            DropdownButtonFormField<String>(
              key: ValueKey(_vehiculoSeleccionado),
              initialValue: _vehiculoSeleccionado,
              decoration: _decoracionCampo(label: 'Vehículo'),
              items: vehiculos.map((vehiculo) {
                return DropdownMenuItem(
                  value: vehiculo.id,
                  child: Text(
                    '${vehiculo.marca} ${vehiculo.modelo} ${vehiculo.anio}',
                  ),
                );
              }).toList(),
              onChanged: (valor) {
                setState(() {
                  _vehiculoSeleccionado = valor;
                  if (valor != null) {
                    final v = vehiculos.firstWhere((e) => e.id == valor);
                    if (!_estaEditando && v.kilometraje != null) {
                      _kilometrajeControlador.text =
                          v.kilometraje.toString();
                    }
                  }
                });
              },
              validator: (valor) =>
                  valor == null ? 'Selecciona un vehículo' : null,
            ),
            const SizedBox(height: 14),

            // TARJETA INFORMATIVA DEL VEHÍCULO SELECCIONADO
            if (vehiculoActivo != null) ...[
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: _colorTarjetaVehiculo,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${vehiculoActivo.marca} ${vehiculoActivo.modelo}',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF111827),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Año: ${vehiculoActivo.anio}',
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.grey.shade700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Placa: ${vehiculoActivo.placa}',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Colors.blue.shade700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Kilometraje actual: ${vehiculoActivo.kilometraje ?? 0} km',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF111827),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
            ],

            // TIPO DE MANTENIMIENTO
            _filaConIcono(
              icono: Icons.build_rounded,
              colorIcono: Colors.blueGrey.shade700,
              campo: DropdownButtonFormField<String>(
                key: ValueKey(_tipoSeleccionado),
                initialValue: _tipoSeleccionado,
                decoration:
                    _decoracionCampo(label: 'Tipo de mantenimiento'),
                items: tipos.map((tipo) {
                  return DropdownMenuItem(
                    value: tipo.id,
                    child: Text(tipo.nombre),
                  );
                }).toList(),
                onChanged: (valor) {
                  setState(() {
                    _tipoSeleccionado = valor;
                  });
                },
                validator: (valor) => valor == null
                    ? 'Selecciona un tipo de mantenimiento'
                    : null,
              ),
            ),

            // FECHA DEL MANTENIMIENTO
            _filaConIcono(
              icono: Icons.calendar_month_rounded,
              colorIcono: Colors.red.shade600,
              campo: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: _seleccionarFecha,
                child: InputDecorator(
                  decoration: _decoracionCampo(
                    label: 'Fecha del mantenimiento',
                    suffixIcon: Icon(
                      Icons.event,
                      color: Colors.blue.shade700,
                    ),
                  ),
                  child: Text(
                    fechaFormateada,
                    style: const TextStyle(
                      fontSize: 16,
                      color: Color(0xFF111827),
                    ),
                  ),
                ),
              ),
            ),

            // KILOMETRAJE EN EL QUE SE REALIZÓ
            _filaConIcono(
              icono: Icons.speed_rounded,
              colorIcono: Colors.blue.shade700,
              campo: TextFormField(
                controller: _kilometrajeControlador,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                decoration: _decoracionCampo(
                  label: 'Kilometraje del servicio',
                  hint: 'Ej: 113000',
                  suffixText: 'km',
                ),
                validator: (valor) {
                  final kilometraje = int.tryParse(valor ?? '');
                  if (kilometraje == null || kilometraje < 0) {
                    return 'Ingresa un kilometraje válido';
                  }
                  return null;
                },
              ),
            ),

            // REPETIR CADA (KM) - RECORDATORIO PREVENTIVO
            _filaConIcono(
              icono: Icons.notifications_active_rounded,
              colorIcono: Colors.orange.shade700,
              campo: TextFormField(
                controller: _intervaloControlador,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                decoration: _decoracionCampo(
                  label: 'Repetir cada (opcional)',
                  hint: 'Ej: 5000',
                  suffixText: 'km',
                ),
                validator: (valor) {
                  if (valor == null || valor.trim().isEmpty) return null;
                  final intervalo = int.tryParse(valor.trim());
                  if (intervalo == null || intervalo <= 0) {
                    return 'Ingresa un valor mayor a 0';
                  }
                  return null;
                },
              ),
            ),

            if (proximoKm != null) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.blue.shade200),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.event_repeat, color: Colors.blue),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Próximo mantenimiento programado a los $proximoKm km '
                        '(aviso cuando falten 100 km).',
                        style: TextStyle(
                          color: Colors.blue.shade900,
                          fontWeight: FontWeight.w500,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            // COSTO (OPCIONAL)
            _filaConIcono(
              icono: Icons.monetization_on_rounded,
              colorIcono: Colors.amber.shade700,
              campo: TextFormField(
                controller: _costoControlador,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: _decoracionCampo(
                  label: 'Costo (opcional)',
                  hint: '0.00',
                  suffixText: 'USD',
                ),
                validator: (valor) {
                  if (valor == null || valor.trim().isEmpty) return null;
                  final costo = double.tryParse(valor.trim());
                  if (costo == null || !costo.isFinite || costo < 0) {
                    return 'Ingresa un costo válido';
                  }
                  return null;
                },
              ),
            ),

            // TALLER / OBSERVACIONES (OPCIONAL)
            _filaConIcono(
              icono: Icons.store_mall_directory_rounded,
              colorIcono: Colors.redAccent.shade200,
              campo: TextFormField(
                controller: _observacionesControlador,
                maxLines: 2,
                decoration: _decoracionCampo(
                  label: 'Taller / Observaciones (opcional)',
                  hint: 'Nombre del taller o detalles del servicio',
                ),
              ),
            ),

            const SizedBox(height: 12),

            // BOTÓN PRINCIPAL GUARDAR
            ElevatedButton.icon(
              onPressed: _guardando ? null : _guardarMantenimiento,
              icon: _guardando
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Icon(
                      _estaEditando ? Icons.edit : Icons.save_rounded,
                    ),
              label: Text(
                _guardando
                    ? 'Guardando...'
                    : _estaEditando
                        ? 'Actualizar mantenimiento'
                        : 'Guardar mantenimiento',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: _colorAzulHeader,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}