import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:barber_osbao/packages/design_system/theme/theme_colors.dart';
import 'package:barber_osbao/packages/design_system/atoms/app_avatar.dart';
import 'package:barber_osbao/packages/design_system/molecules/app_input.dart';
import 'package:barber_osbao/packages/design_system/organisms/app_dialog.dart';
import 'package:barber_osbao/packages/core/shared/state/app_state.dart';
import 'package:barber_osbao/features/agenda/domain/models/agendamento.dart';
import 'package:barber_osbao/features/agenda/presentation/controllers/agenda_controller.dart';
import 'package:barber_osbao/features/clientes/presentation/controllers/clientes_controller.dart';
import 'package:barber_osbao/features/funcionarios/presentation/controllers/funcionarios_controller.dart';
import 'package:barber_osbao/features/servicos/presentation/controllers/servicos_controller.dart';
import 'package:barber_osbao/features/configuracoes/presentation/controllers/configuracoes_controller.dart';
import 'package:barber_osbao/packages/core/utils/app_formatters.dart';
import 'package:barber_osbao/packages/core/utils/app_masks.dart';

class _ClientItem {
  final String id;
  final String name;
  final String phone;
  final String avatarUrl;

  const _ClientItem({
    required this.id,
    required this.name,
    required this.phone,
    required this.avatarUrl,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _ClientItem && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}

class _BarberItem {
  final String id;
  final String name;
  final String cargo;
  final String avatarUrl;

  const _BarberItem({
    required this.id,
    required this.name,
    required this.cargo,
    required this.avatarUrl,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _BarberItem && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}

class AppointmentFormDialog extends ConsumerStatefulWidget {
  final AppState<List<dynamic>>? clientsState;
  final AppState<List<dynamic>>? employeesState;
  final AppState<List<dynamic>>? servicesState;
  final Agendamento? appointment;

  const AppointmentFormDialog({
    super.key,
    this.clientsState,
    this.employeesState,
    this.servicesState,
    this.appointment,
  });

  @override
  ConsumerState<AppointmentFormDialog> createState() =>
      _AppointmentFormDialogState();
}

class _AppointmentFormDialogState
    extends ConsumerState<AppointmentFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _notesController;
  late final TextEditingController _dateController;
  late final TextEditingController _timeController;
  late final TextEditingController _priceController;

  _ClientItem? _selectedClientItem;
  _BarberItem? _selectedBarberItem;
  String? _selectedService;
  late String _status;
  String? _conflictError;

  final List<_ClientItem> _clientItems = [];
  final List<_BarberItem> _barberItems = [];
  final List<String> _services = [];

  @override
  void initState() {
    super.initState();
    final apt = widget.appointment;
    _notesController = TextEditingController(text: apt?.notes ?? '');
    _dateController = TextEditingController(text: apt?.date ?? '');
    _timeController = TextEditingController(text: apt?.time ?? '');
    _priceController = TextEditingController(
      text: apt != null ? AppMasks.formatCurrencyValue(apt.price) : '',
    );

    // Extract dynamic dropdown items, filtering active clients
    final List<dynamic>? cData =
        widget.clientsState?.data ?? ref.read(clientesControllerProvider).data;
    if (cData != null) {
      for (final c in cData) {
        final isActive = c.status == 'active';
        final isCurrent = apt != null && c.name == apt.clientName;
        if (isActive || isCurrent) {
          _clientItems.add(_ClientItem(
            id: c.id ?? c.name,
            name: c.name,
            phone: c.phone ?? '',
            avatarUrl: c.avatarUrl ?? '',
          ));
        }
      }
    }
    if (_clientItems.isEmpty) {
      _clientItems.addAll([
        const _ClientItem(id: 'c1', name: 'João Silva', phone: '(11) 98765-4321', avatarUrl: ''),
        const _ClientItem(id: 'c2', name: 'Lucas Ferreira', phone: '(11) 97654-3210', avatarUrl: ''),
        const _ClientItem(id: 'c3', name: 'Rafael Costa', phone: '(11) 96543-2109', avatarUrl: ''),
        const _ClientItem(id: 'c4', name: 'Bruno Albuquerque', phone: '(11) 95432-1098', avatarUrl: ''),
        const _ClientItem(id: 'c5', name: 'Matheus Lima', phone: '(11) 94321-0987', avatarUrl: ''),
      ]);
    }

    final List<dynamic>? eData = widget.employeesState?.data ??
        ref.read(funcionariosControllerProvider).data;
    if (eData != null) {
      for (final f in eData) {
        final isBarber = f.cargo.toString().toLowerCase().contains('barbeiro');
        final isActive = f.status == true;
        final isCurrent = apt != null && f.name == apt.barberName;
        if (isBarber && (isActive || isCurrent)) {
          _barberItems.add(_BarberItem(
            id: f.id ?? f.name,
            name: f.name,
            cargo: f.cargo ?? 'Barbeiro',
            avatarUrl: f.avatarUrl ?? '',
          ));
        }
      }
    }
    if (_barberItems.isEmpty) {
      _barberItems.addAll([
        const _BarberItem(id: 'b1', name: 'Marcos Silva', cargo: 'Barbeiro Master', avatarUrl: ''),
        const _BarberItem(id: 'b2', name: 'Arthur Santos', cargo: 'Barbeiro Especialista', avatarUrl: ''),
        const _BarberItem(id: 'b3', name: 'Gabriel Neves', cargo: 'Barbeiro Clássico', avatarUrl: ''),
      ]);
    }

    final List<dynamic>? sData = widget.servicesState?.data ??
        ref.read(servicosControllerProvider).data;
    if (sData != null) {
      for (final s in sData) {
        if (s.status == true || (apt != null && s.name == apt.services)) {
          _services.add(s.name as String);
        }
      }
    }
    if (_services.isEmpty) {
      _services.addAll([
        'Corte de Cabelo',
        'Barba Completa',
        'Combo Cabelo + Barba',
        'Corte Infantil',
        'Corte Degradê Navalhado',
        'Design de Sobrancelha',
      ]);
    }

    if (apt != null) {
      _selectedClientItem = _clientItems.cast<_ClientItem?>().firstWhere(
            (c) => c?.name == apt.clientName,
            orElse: () {
              final fallback = _ClientItem(
                id: apt.clientName,
                name: apt.clientName,
                phone: '',
                avatarUrl: '',
              );
              _clientItems.insert(0, fallback);
              return fallback;
            },
          );

      _selectedBarberItem = _barberItems.cast<_BarberItem?>().firstWhere(
            (b) => b?.name == apt.barberName,
            orElse: () {
              final fallback = _BarberItem(
                id: apt.barberName,
                name: apt.barberName,
                cargo: 'Barbeiro',
                avatarUrl: '',
              );
              _barberItems.insert(0, fallback);
              return fallback;
            },
          );

      final sName = apt.services.trim();
      if (sName.isNotEmpty && !_services.contains(sName)) {
        _services.insert(0, sName);
      }
      _selectedService = sName;
      _status = apt.status;
    } else {
      _selectedClientItem = null;
      _selectedBarberItem = null;
      _selectedService = null;
      _status = 'confirmed';
    }
  }

  @override
  void dispose() {
    _notesController.dispose();
    _dateController.dispose();
    _timeController.dispose();
    _priceController.dispose();
    super.dispose();
  }

  int _getServiceDurationMinutes(String? serviceName) {
    if (serviceName == null || serviceName.trim().isEmpty) return 30;
    final cleanName = serviceName.trim().toLowerCase();
    final List<dynamic>? sData = widget.servicesState?.data ??
        ref.read(servicosControllerProvider).data;
    if (sData != null) {
      for (final s in sData) {
        final sClean = s.name.toString().trim().toLowerCase();
        if (sClean == cleanName || sClean.contains(cleanName) || cleanName.contains(sClean)) {
          return s.durationMinutes as int;
        }
      }
    }
    if (cleanName.contains('combo') || (cleanName.contains('corte') && cleanName.contains('barba'))) {
      return 60;
    }
    if (cleanName.contains('platinado') || cleanName.contains('química') || cleanName.contains('luzes')) {
      return 90;
    }
    if (cleanName.contains('sobrancelha')) {
      return 15;
    }
    final settings = ref.read(businessSettingsControllerProvider).data;
    return int.tryParse(settings?.slotInterval ?? '30') ?? 30;
  }

  void _onServiceChanged(String val) {
    setState(() {
      _selectedService = val;
      _conflictError = null;

      // Auto-fill service price if empty or changing
      final List<dynamic>? sData = widget.servicesState?.data ??
          ref.read(servicosControllerProvider).data;
      if (sData != null) {
        for (final s in sData) {
          if (s.name == val) {
            _priceController.text =
                AppMasks.formatCurrencyValue(s.price as double);
            return;
          }
        }
      }

      if (val.contains('Combo')) {
        _priceController.text = '70,00';
      } else if (val.contains('Barba')) {
        _priceController.text = '35,00';
      } else if (val.contains('Sobrancelha')) {
        _priceController.text = '25,00';
      } else {
        _priceController.text = '50,00';
      }
    });
  }

  Future<void> _selectDate() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    DateTime initDate = DateTime.now();
    if (_dateController.text.isNotEmpty) {
      final parts = _dateController.text.split('-');
      if (parts.length == 3) {
        initDate = DateTime(
          int.tryParse(parts[0]) ?? initDate.year,
          int.tryParse(parts[1]) ?? initDate.month,
          int.tryParse(parts[2]) ?? initDate.day,
        );
      }
    }

    final picked = await showDialog<DateTime>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: isDark ? ThemeColors.darkSurface : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360, maxHeight: 400),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: CalendarDatePicker(
              initialDate: initDate,
              firstDate: DateTime(2025, 1, 1),
              lastDate: DateTime(2027, 12, 31),
              onDateChanged: (val) => Navigator.of(ctx).pop(val),
            ),
          ),
        ),
      ),
    );

    if (picked != null) {
      final formattedStr =
          '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
      setState(() {
        _dateController.text = formattedStr;
        _conflictError = null;
      });
    }
  }

  Future<void> _selectTime() async {
    TimeOfDay initTime = const TimeOfDay(hour: 9, minute: 0);
    if (_timeController.text.isNotEmpty) {
      final parts = _timeController.text.split(':');
      if (parts.length == 2) {
        initTime = TimeOfDay(
          hour: int.tryParse(parts[0]) ?? 9,
          minute: int.tryParse(parts[1]) ?? 0,
        );
      }
    }

    final picked = await showTimePicker(
      context: context,
      initialTime: initTime,
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child!,
        );
      },
    );

    if (picked != null) {
      final timeStr =
          '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
      setState(() {
        _timeController.text = timeStr;
        _conflictError = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final appointment = widget.appointment;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AppResponsiveDialog(
      title: appointment == null ? 'Novo Agendamento' : 'Editar Agendamento',
      subtitle: appointment == null
          ? 'Agende um novo horário para o cliente com o profissional selecionado'
          : 'Atualize os dados, horário ou status do agendamento',
      maxWidth: 640,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            'Cancelar',
            style: TextStyle(
              color: isDark ? Colors.white70 : Colors.black54,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 8),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: ThemeColors.primary,
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          onPressed: () {
            if (_formKey.currentState?.validate() ?? false) {
              final targetDate = _dateController.text.trim();
              final targetTime = _timeController.text.trim();

              if (_selectedClientItem == null) {
                setState(() => _conflictError = 'Selecione o cliente.');
                return;
              }
              if (_selectedBarberItem == null) {
                setState(() => _conflictError = 'Selecione o barbeiro.');
                return;
              }
              if (_selectedService == null || _selectedService!.isEmpty) {
                setState(() => _conflictError = 'Selecione o serviço.');
                return;
              }

              // Overlap conflict prevention using service duration / slot interval
              if (_status != 'cancelled') {
                final agendaState = ref.read(agendaControllerProvider);
                final existingList = agendaState.data ?? [];

                final targetParts = targetTime.split(':');
                final targetStartMin = (int.tryParse(targetParts[0]) ?? 0) * 60 +
                    (int.tryParse(targetParts[1]) ?? 0);
                final targetDuration = _getServiceDurationMinutes(_selectedService);
                final targetEndMin = targetStartMin + targetDuration;

                for (final existing in existingList) {
                  if (existing.id == appointment?.id) {
                    continue;
                  }
                  if (existing.status == 'cancelled') {
                    continue;
                  }
                  if (existing.barberName.trim().toLowerCase() !=
                      _selectedBarberItem!.name.trim().toLowerCase()) {
                    continue;
                  }
                  if (existing.date != targetDate) {
                    continue;
                  }

                  final exParts = existing.time.split(':');
                  if (exParts.length != 2) {
                    continue;
                  }
                  final exStartMin = (int.tryParse(exParts[0]) ?? 0) * 60 +
                      (int.tryParse(exParts[1]) ?? 0);
                  final exDuration = _getServiceDurationMinutes(existing.services);
                  final exEndMin = exStartMin + exDuration;

                  // Overlap condition
                  if (targetStartMin < exEndMin && targetEndMin > exStartMin) {
                    final exEndH = (exEndMin ~/ 60).toString().padLeft(2, '0');
                    final exEndM = (exEndMin % 60).toString().padLeft(2, '0');
                    setState(() {
                      _conflictError =
                          'O profissional ${_selectedBarberItem!.name} já possui atendimento agendado das ${existing.time} às $exEndH:$exEndM ($exDuration min) com "${existing.clientName}". Horário livre a partir das $exEndH:$exEndM.';
                    });
                    return;
                  }
                }
              }

              final cleanPrice = AppMasks.parseCurrency(_priceController.text);

              final newApt = Agendamento(
                id: appointment?.id ?? '',
                clientName: _selectedClientItem!.name,
                barberName: _selectedBarberItem!.name,
                services: _selectedService!,
                date: targetDate,
                time: targetTime,
                price: cleanPrice,
                status: _status,
                notes: _notesController.text.trim(),
              );

              if (appointment == null) {
                ref
                    .read(agendaControllerProvider.notifier)
                    .addAgendamento(newApt);
              } else {
                ref
                    .read(agendaControllerProvider.notifier)
                    .editAgendamento(newApt);
              }
              Navigator.of(context).pop();
            }
          },
          child: const Text(
            'Salvar Agendamento',
            style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
          ),
        ),
      ],
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_conflictError != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: ThemeColors.danger.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: ThemeColors.danger.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.error_outline,
                      color: ThemeColors.danger,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _conflictError!,
                        style: const TextStyle(
                          color: ThemeColors.danger,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Cliente',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white70 : Colors.black87,
                  ),
                ),
                const SizedBox(height: 6),
                DropdownButtonFormField<_ClientItem>(
                  dropdownColor:
                      isDark ? ThemeColors.darkSurface : Colors.white,
                  initialValue: _selectedClientItem,
                  hint: Text(
                    'Selecione o cliente',
                    style: TextStyle(
                      color: isDark ? Colors.white38 : Colors.grey.shade400,
                      fontSize: 14,
                    ),
                  ),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: isDark
                        ? ThemeColors.darkSurface
                        : Colors.grey.shade50,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(
                        color: isDark
                            ? ThemeColors.darkBorder
                            : Colors.grey.shade300,
                        width: 1.0,
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(
                        color: isDark
                            ? ThemeColors.darkBorder
                            : Colors.grey.shade300,
                        width: 1.0,
                      ),
                    ),
                  ),
                  style: TextStyle(
                    color: isDark ? Colors.white : Colors.black87,
                    fontSize: 14,
                  ),
                  validator: (val) =>
                      val == null ? 'Selecione o cliente' : null,
                  selectedItemBuilder: (context) {
                    return _clientItems.map((c) {
                      return Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AppAvatar(url: c.avatarUrl, name: c.name, size: 24),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              c.phone.isNotEmpty ? '${c.name} (${c.phone})' : c.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: isDark ? Colors.white : Colors.black87,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        ],
                      );
                    }).toList();
                  },
                  items: _clientItems
                      .map(
                        (c) => DropdownMenuItem<_ClientItem>(
                          value: c,
                          child: Row(
                            children: [
                              AppAvatar(url: c.avatarUrl, name: c.name, size: 28),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      c.name,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13,
                                        color: isDark ? Colors.white : Colors.black87,
                                      ),
                                    ),
                                    Text(
                                      c.phone.isNotEmpty ? c.phone : 'Sem telefone',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: isDark ? Colors.white54 : Colors.grey.shade600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() {
                        _selectedClientItem = val;
                        _conflictError = null;
                      });
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Barbeiro',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<_BarberItem>(
                        dropdownColor:
                            isDark ? ThemeColors.darkSurface : Colors.white,
                        initialValue: _selectedBarberItem,
                        hint: Text(
                          'Selecione o barbeiro',
                          style: TextStyle(
                            color: isDark
                                ? Colors.white38
                                : Colors.grey.shade400,
                            fontSize: 14,
                          ),
                        ),
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: isDark
                              ? ThemeColors.darkSurface
                              : Colors.grey.shade50,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide(
                              color: isDark
                                  ? ThemeColors.darkBorder
                                  : Colors.grey.shade300,
                              width: 1.0,
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide(
                              color: isDark
                                  ? ThemeColors.darkBorder
                                  : Colors.grey.shade300,
                              width: 1.0,
                            ),
                          ),
                        ),
                        style: TextStyle(
                          color: isDark ? Colors.white : Colors.black87,
                          fontSize: 14,
                        ),
                        validator: (val) => val == null
                            ? 'Selecione o barbeiro'
                            : null,
                        selectedItemBuilder: (context) {
                          return _barberItems.map((b) {
                            return Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AppAvatar(url: b.avatarUrl, name: b.name, size: 24),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    '${b.name} (${b.cargo})',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: isDark ? Colors.white : Colors.black87,
                                      fontSize: 14,
                                    ),
                                  ),
                                ),
                              ],
                            );
                          }).toList();
                        },
                        items: _barberItems
                            .map(
                              (b) =>
                                  DropdownMenuItem<_BarberItem>(
                                    value: b,
                                    child: Row(
                                      children: [
                                        AppAvatar(url: b.avatarUrl, name: b.name, size: 28),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                b.name,
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w600,
                                                  fontSize: 13,
                                                  color: isDark ? Colors.white : Colors.black87,
                                                ),
                                              ),
                                              Text(
                                                b.cargo,
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  color: isDark ? Colors.white54 : Colors.grey.shade600,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                            )
                            .toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setState(() {
                              _selectedBarberItem = val;
                              _conflictError = null;
                            });
                          }
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Serviço Principal',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<String>(
                        dropdownColor:
                            isDark ? ThemeColors.darkSurface : Colors.white,
                        initialValue: _selectedService,
                        hint: Text(
                          'Selecione o serviço',
                          style: TextStyle(
                            color: isDark
                                ? Colors.white38
                                : Colors.grey.shade400,
                            fontSize: 14,
                          ),
                        ),
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: isDark
                              ? ThemeColors.darkSurface
                              : Colors.grey.shade50,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide(
                              color: isDark
                                  ? ThemeColors.darkBorder
                                  : Colors.grey.shade300,
                              width: 1.0,
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide(
                              color: isDark
                                  ? ThemeColors.darkBorder
                                  : Colors.grey.shade300,
                              width: 1.0,
                            ),
                          ),
                        ),
                        style: TextStyle(
                          color: isDark ? Colors.white : Colors.black87,
                          fontSize: 14,
                        ),
                        validator: (val) => val == null || val.isEmpty
                            ? 'Selecione o serviço'
                            : null,
                        items: _services
                            .map(
                              (s) =>
                                  DropdownMenuItem(value: s, child: Text(s)),
                            )
                            .toList(),
                        onChanged: (val) {
                          if (val != null) _onServiceChanged(val);
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: _selectDate,
                    borderRadius: BorderRadius.circular(8),
                    child: IgnorePointer(
                      child: AppInput(
                        label: 'Data do Atendimento',
                        placeholder: 'Toque para selecionar',
                        controller: TextEditingController(
                          text: _dateController.text.isNotEmpty
                              ? AppFormatters.formatDate(_dateController.text)
                              : '',
                        ),
                        suffixIcon: const Icon(
                          Icons.calendar_today,
                          size: 18,
                          color: ThemeColors.primary,
                        ),
                        validator: (_) => _dateController.text.isEmpty
                            ? 'Data obrigatória'
                            : null,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: InkWell(
                    onTap: _selectTime,
                    borderRadius: BorderRadius.circular(8),
                    child: IgnorePointer(
                      child: AppInput(
                        label: 'Horário do Atendimento',
                        placeholder: 'Toque para selecionar',
                        controller: _timeController,
                        suffixIcon: const Icon(
                          Icons.access_time,
                          size: 18,
                          color: ThemeColors.primary,
                        ),
                        validator: (_) => _timeController.text.isEmpty
                            ? 'Horário obrigatório'
                            : null,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: AppInput(
                    label: 'Valor Cobrado (R\$)',
                    placeholder: '0,00',
                    controller: _priceController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [AppMasks.currency],
                    validator: AppValidators.currency(required: true, min: 0.01),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Status',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<String>(
                        dropdownColor:
                            isDark ? ThemeColors.darkSurface : Colors.white,
                        initialValue: _status,
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: isDark
                              ? ThemeColors.darkSurface
                              : Colors.grey.shade50,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide(
                              color: isDark
                                  ? ThemeColors.darkBorder
                                  : Colors.grey.shade300,
                              width: 1.0,
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide(
                              color: isDark
                                  ? ThemeColors.darkBorder
                                  : Colors.grey.shade300,
                              width: 1.0,
                            ),
                          ),
                        ),
                        style: TextStyle(
                          color: isDark ? Colors.white : Colors.black87,
                          fontSize: 14,
                        ),
                        items: appointment == null
                            ? const [
                                DropdownMenuItem(
                                  value: 'pending',
                                  child: Text('Pendente'),
                                ),
                                DropdownMenuItem(
                                  value: 'confirmed',
                                  child: Text('Confirmado'),
                                ),
                              ]
                            : const [
                                DropdownMenuItem(
                                  value: 'pending',
                                  child: Text('Pendente'),
                                ),
                                DropdownMenuItem(
                                  value: 'confirmed',
                                  child: Text('Confirmado'),
                                ),
                                DropdownMenuItem(
                                  value: 'completed',
                                  child: Text('Finalizado'),
                                ),
                                DropdownMenuItem(
                                  value: 'cancelled',
                                  child: Text('Cancelado'),
                                ),
                              ],
                        onChanged: (val) {
                          if (val != null) setState(() => _status = val);
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            AppInput(
              label: 'Observações do Agendamento',
              placeholder: 'Ex: Cabelo molhado, deseja degradê baixo...',
              controller: _notesController,
              maxLines: 2,
            ),
          ],
        ),
      ),
    );
  }
}
