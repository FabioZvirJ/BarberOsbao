import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:barber_osbao/packages/design_system/theme/theme_colors.dart';
import 'package:barber_osbao/packages/design_system/molecules/app_input.dart';
import 'package:barber_osbao/packages/design_system/molecules/app_image_upload.dart';
import 'package:barber_osbao/packages/design_system/organisms/app_dialog.dart';
import 'package:barber_osbao/packages/core/utils/app_masks.dart';
import 'package:barber_osbao/features/funcionarios/domain/models/funcionario.dart';
import 'package:barber_osbao/features/funcionarios/presentation/controllers/funcionarios_controller.dart';
import 'package:barber_osbao/features/filiais/application/branches_controller.dart';

class FuncionarioFormDialog extends ConsumerStatefulWidget {
  final Funcionario? employee;

  const FuncionarioFormDialog({super.key, this.employee});

  @override
  ConsumerState<FuncionarioFormDialog> createState() =>
      _FuncionarioFormDialogState();
}

class _FuncionarioFormDialogState
    extends ConsumerState<FuncionarioFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _cargoController;
  late final TextEditingController _phoneController;
  late final TextEditingController _emailController;
  late final TextEditingController _cpfController;
  late final TextEditingController _commissionRateController;
  late final TextEditingController _avatarUrlController;
  final TextEditingController _newSpecialtyController = TextEditingController();

  late List<String> _specialties;
  late bool _active;
  String? _selectedBranchId;

  bool _workWeekdays = true;
  String _weekStart = '09:00';
  String _weekEnd = '18:00';

  bool _workSaturday = true;
  String _satStart = '09:00';
  String _satEnd = '13:00';

  bool _workSunday = false;
  String _sunStart = '09:00';
  String _sunEnd = '13:00';

  static const _timeSlots = [
    '07:00', '07:30', '08:00', '08:30', '09:00', '09:30',
    '10:00', '10:30', '11:00', '11:30', '12:00', '12:30',
    '13:00', '13:30', '14:00', '14:30', '15:00', '15:30',
    '16:00', '16:30', '17:00', '17:30', '18:00', '18:30',
    '19:00', '19:30', '20:00', '20:30', '21:00', '21:30', '22:00',
  ];

  static const _catalogSpecialties = [
    'Corte Tradicional',
    'Degradê / Fade',
    'Barba Terapia',
    'Pigmentação',
    'Design de Sobrancelha',
    'Platinado / Luzes',
    'Corte Infantil',
    'Selagem / Alisamento',
    'Limpeza de Pele',
  ];

  @override
  void initState() {
    super.initState();
    final f = widget.employee;
    _nameController = TextEditingController(text: f?.name ?? '');
    _cargoController = TextEditingController(text: f?.cargo ?? '');
    _phoneController = TextEditingController(text: f?.phone ?? '');
    _emailController = TextEditingController(text: f?.email ?? '');
    _cpfController = TextEditingController(text: f?.cpf ?? '');
    _commissionRateController = TextEditingController(
      text: f != null ? (f.commissionRate * 100).toStringAsFixed(0) : '',
    );
    _avatarUrlController = TextEditingController(text: f?.avatarUrl ?? '');
    _specialties = f != null ? List<String>.from(f.specialties) : [];
    _active = f?.status ?? true;
    _selectedBranchId = f?.branchId;

    if (f != null && f.diasDisponiveis.isNotEmpty) {
      _workWeekdays = f.diasDisponiveis.any(
        (d) => ['Segunda', 'Terça', 'Quarta', 'Quinta', 'Sexta'].contains(d),
      );
      _workSaturday = f.diasDisponiveis.contains('Sábado');
      _workSunday = f.diasDisponiveis.contains('Domingo');

      final hoursMatches = RegExp(r'(\d{2}:\d{2})')
          .allMatches(f.horarioTrabalho)
          .map((m) => m.group(0)!)
          .toList();
      if (hoursMatches.length >= 2) {
        if (_timeSlots.contains(hoursMatches[0])) _weekStart = hoursMatches[0];
        if (_timeSlots.contains(hoursMatches[1])) _weekEnd = hoursMatches[1];
      }
      if (hoursMatches.length >= 4) {
        if (_timeSlots.contains(hoursMatches[2])) _satStart = hoursMatches[2];
        if (_timeSlots.contains(hoursMatches[3])) _satEnd = hoursMatches[3];
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _cargoController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _cpfController.dispose();
    _commissionRateController.dispose();
    _avatarUrlController.dispose();
    _newSpecialtyController.dispose();
    super.dispose();
  }

  void _addSpecialty(String val) {
    final trimmed = val.trim();
    if (trimmed.isNotEmpty && !_specialties.contains(trimmed)) {
      setState(() {
        _specialties.add(trimmed);
        _newSpecialtyController.clear();
      });
    }
  }

  Widget _buildScheduleRow({
    required BuildContext context,
    required String label,
    required bool enabled,
    required ValueChanged<bool> onToggle,
    required String start,
    required String end,
    required ValueChanged<String> onStartChanged,
    required ValueChanged<String> onEndChanged,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? ThemeColors.darkSurface : Colors.grey.shade50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isDark ? ThemeColors.darkBorder : Colors.grey.shade200,
        ),
      ),
      child: Row(
        children: [
          Checkbox(
            value: enabled,
            activeColor: ThemeColors.primary,
            checkColor: Colors.black,
            onChanged: (val) => onToggle(val ?? false),
          ),
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
          ),
          const Spacer(),
          if (enabled) ...[
            _buildTimeDropdown(
              context: context,
              value: start,
              onChanged: onStartChanged,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                'às',
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.white54 : Colors.black54,
                ),
              ),
            ),
            _buildTimeDropdown(
              context: context,
              value: end,
              onChanged: onEndChanged,
            ),
          ] else ...[
            Text(
              'Folga',
              style: TextStyle(
                fontSize: 12,
                fontStyle: FontStyle.italic,
                color: isDark ? Colors.white38 : Colors.black38,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTimeDropdown({
    required BuildContext context,
    required String value,
    required ValueChanged<String> onChanged,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(
        color: isDark ? ThemeColors.darkBg : Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isDark ? ThemeColors.darkBorder : Colors.grey.shade300,
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _timeSlots.contains(value) ? value : _timeSlots.first,
          isDense: true,
          dropdownColor: isDark ? ThemeColors.darkSurface : Colors.white,
          style: TextStyle(
            color: isDark ? Colors.white : Colors.black87,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
          items: _timeSlots.map((time) {
            return DropdownMenuItem<String>(
              value: time,
              child: Text(time),
            );
          }).toList(),
          onChanged: (newVal) {
            if (newVal != null) onChanged(newVal);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final employee = widget.employee;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final branches = ref.watch(branchesProvider).value ?? [];

    final existingEmployees =
        ref.watch(funcionariosControllerProvider).data ?? [];
    final allKnownSpecialties = <String>{
      ..._catalogSpecialties,
      for (final emp in existingEmployees) ...emp.specialties,
    };
    final availableSuggestions = allKnownSpecialties
        .where((s) => !_specialties.contains(s))
        .toList();

    return AppResponsiveDialog(
      title: employee == null ? 'Cadastrar Funcionário' : 'Editar Funcionário',
      subtitle: employee == null
          ? 'Cadastre um novo barbeiro ou colaborador da barbearia'
          : 'Atualize os dados cadastrais, horários e comissões',
      maxWidth: 660,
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
              final commRateParsed =
                  double.tryParse(
                    _commissionRateController.text.trim().replaceAll(',', '.'),
                  ) ??
                  0.0;
              final commVal = commRateParsed / 100.0;

              final scheduleParts = <String>[];
              final computedDays = <String>[];
              final computedFolgas = <String>[];

              if (_workWeekdays) {
                scheduleParts.add('Seg-Sex: $_weekStart às $_weekEnd');
                computedDays.addAll([
                  'Segunda',
                  'Terça',
                  'Quarta',
                  'Quinta',
                  'Sexta',
                ]);
              } else {
                computedFolgas.addAll([
                  'Segunda',
                  'Terça',
                  'Quarta',
                  'Quinta',
                  'Sexta',
                ]);
              }

              if (_workSaturday) {
                scheduleParts.add('Sáb: $_satStart às $_satEnd');
                computedDays.add('Sábado');
              } else {
                computedFolgas.add('Sábado');
              }

              if (_workSunday) {
                scheduleParts.add('Dom: $_sunStart às $_sunEnd');
                computedDays.add('Domingo');
              } else {
                computedFolgas.add('Domingo');
              }

              final finalHorario = scheduleParts.isNotEmpty
                  ? scheduleParts.join(' • ')
                  : 'Sem horário cadastrado';

              final newFunc = Funcionario(
                id: employee?.id ?? '',
                name: _nameController.text.trim(),
                avatarUrl: _avatarUrlController.text.trim(),
                cargo: _cargoController.text.trim(),
                phone: _phoneController.text.trim(),
                email: _emailController.text.trim(),
                cpf: _cpfController.text.trim(),
                specialties: _specialties.isNotEmpty
                    ? _specialties
                    : ['Atendimento Geral'],
                commissionRate: commVal,
                horarioTrabalho: finalHorario,
                diasDisponiveis: computedDays,
                folgas: computedFolgas,
                status: _active,
                rating: employee?.rating ?? 5.0,
                branchId: _selectedBranchId,
              );

              if (employee == null) {
                ref
                    .read(funcionariosControllerProvider.notifier)
                    .addFuncionario(newFunc);
              } else {
                ref
                    .read(funcionariosControllerProvider.notifier)
                    .editFuncionario(newFunc);
              }
              Navigator.of(context).pop();
            }
          },
          child: const Text(
            'Salvar Funcionário',
            style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
          ),
        ),
      ],
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Active toggle on top as requested
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.03)
                    : Colors.grey.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isDark ? ThemeColors.darkBorder : Colors.grey.shade200,
                ),
              ),
              child: SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                title: Text(
                  'Funcionário Ativo para Agenda',
                  style: TextStyle(
                    color: isDark ? Colors.white : Colors.black87,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  'Habilita o profissional para receber agendamentos de clientes',
                  style: TextStyle(
                    color: isDark ? Colors.white54 : Colors.black45,
                    fontSize: 12,
                  ),
                ),
                value: _active,
                activeThumbColor: ThemeColors.primary,
                onChanged: (val) => setState(() => _active = val),
              ),
            ),

            if (branches.isNotEmpty) ...[
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Filial / Unidade de Atendimento',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white70 : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String?>(
                    initialValue: _selectedBranchId,
                    dropdownColor: isDark ? ThemeColors.darkSurface : Colors.white,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(
                        Icons.storefront_outlined,
                        size: 20,
                        color: ThemeColors.primary,
                      ),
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
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide(
                          color: isDark
                              ? ThemeColors.darkBorder
                              : Colors.grey.shade300,
                        ),
                      ),
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: null,
                        child: Text('Todas as Filiais / Geral'),
                      ),
                      ...branches.map(
                        (b) => DropdownMenuItem(
                          value: b.id,
                          child: Text('${b.name} (${b.neighborhood})'),
                        ),
                      ),
                    ],
                    onChanged: (val) => setState(() => _selectedBranchId = val),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],

            AppInput(
              label: 'Nome Completo',
              placeholder: 'Ex: Arthur Mendes',
              controller: _nameController,
              validator: (val) =>
                  val == null || val.trim().isEmpty ? 'Nome obrigatório' : null,
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: AppInput(
                    label: 'Cargo / Função',
                    placeholder: 'Ex: Barbeiro Especialista',
                    controller: _cargoController,
                    validator: (val) =>
                        val == null || val.trim().isEmpty
                            ? 'Cargo obrigatório'
                            : null,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: AppInput(
                    label: 'Comissão (%)',
                    placeholder: 'Ex: 35',
                    controller: _commissionRateController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [AppMasks.percentage],
                    validator: AppValidators.percentage(required: true),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: AppInput(
                    label: 'Telefone',
                    placeholder: '(11) 97777-2222',
                    controller: _phoneController,
                    keyboardType: TextInputType.phone,
                    inputFormatters: [AppMasks.phone],
                    validator: AppValidators.phone(),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: AppInput(
                    label: 'CPF',
                    placeholder: '123.456.789-00',
                    controller: _cpfController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [AppMasks.cpf],
                    validator: AppValidators.cpf(),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            AppInput(
              label: 'E-mail',
              placeholder: 'Ex: arthur@barberosbao.com',
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              validator: AppValidators.email(),
            ),
            const SizedBox(height: 20),

            // Especialidades Section
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Especialidades',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white70 : Colors.black87,
                  ),
                ),
                const SizedBox(height: 8),
                if (_specialties.isNotEmpty) ...[
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _specialties.map((s) {
                      return Chip(
                        label: Text(
                          s,
                          style: const TextStyle(fontSize: 12),
                        ),
                        backgroundColor: isDark
                            ? ThemeColors.darkSurface
                            : Colors.grey.shade100,
                        deleteIcon: const Icon(Icons.close, size: 14),
                        onDeleted: () {
                          setState(() {
                            _specialties.remove(s);
                          });
                        },
                        side: BorderSide(
                          color: isDark
                              ? ThemeColors.darkBorder
                              : Colors.grey.shade300,
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 10),
                ],
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _newSpecialtyController,
                        style: TextStyle(
                          color: isDark ? Colors.white : Colors.black87,
                          fontSize: 13,
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          hintText:
                              'Digite ou selecione uma especialidade abaixo...',
                          hintStyle: TextStyle(
                            color: isDark ? Colors.white38 : Colors.black38,
                            fontSize: 13,
                          ),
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
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide(
                              color: isDark
                                  ? ThemeColors.darkBorder
                                  : Colors.grey.shade300,
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: const BorderSide(
                              color: ThemeColors.primary,
                              width: 1.5,
                            ),
                          ),
                        ),
                        onFieldSubmitted: _addSpecialty,
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: ThemeColors.primary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 13,
                        ),
                      ),
                      onPressed: () =>
                          _addSpecialty(_newSpecialtyController.text),
                      child: const Text(
                        'Adicionar',
                        style: TextStyle(
                          color: Colors.black,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
                if (availableSuggestions.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Sugestões rápidas:',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: isDark ? Colors.white54 : Colors.black54,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: availableSuggestions.map((s) {
                      return ActionChip(
                        avatar: const Icon(Icons.add, size: 13),
                        label: Text(
                          s,
                          style: TextStyle(
                            fontSize: 11,
                            color: isDark ? Colors.white70 : Colors.black87,
                          ),
                        ),
                        backgroundColor: isDark
                            ? ThemeColors.darkSurface
                            : Colors.grey.shade100,
                        side: BorderSide(
                          color: isDark
                              ? ThemeColors.darkBorder
                              : Colors.grey.shade300,
                        ),
                        onPressed: () => _addSpecialty(s),
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 20),

            // Structured Schedule Section
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Jornada e Horário de Trabalho',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white70 : Colors.black87,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Defina os dias e horários em que o profissional estará disponível para agendamento',
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.white38 : Colors.black45,
                  ),
                ),
                const SizedBox(height: 12),
                _buildScheduleRow(
                  context: context,
                  label: 'Segunda a Sexta',
                  enabled: _workWeekdays,
                  onToggle: (v) => setState(() => _workWeekdays = v),
                  start: _weekStart,
                  end: _weekEnd,
                  onStartChanged: (v) => setState(() => _weekStart = v),
                  onEndChanged: (v) => setState(() => _weekEnd = v),
                ),
                const SizedBox(height: 8),
                _buildScheduleRow(
                  context: context,
                  label: 'Sábado',
                  enabled: _workSaturday,
                  onToggle: (v) => setState(() => _workSaturday = v),
                  start: _satStart,
                  end: _satEnd,
                  onStartChanged: (v) => setState(() => _satStart = v),
                  onEndChanged: (v) => setState(() => _satEnd = v),
                ),
                const SizedBox(height: 8),
                _buildScheduleRow(
                  context: context,
                  label: 'Domingo',
                  enabled: _workSunday,
                  onToggle: (v) => setState(() => _workSunday = v),
                  start: _sunStart,
                  end: _sunEnd,
                  onStartChanged: (v) => setState(() => _sunStart = v),
                  onEndChanged: (v) => setState(() => _sunEnd = v),
                ),
              ],
            ),
            const SizedBox(height: 20),

            AppImageUpload(
              label: 'Foto do Profissional / Barbeiro',
              controller: _avatarUrlController,
              height: 140,
              helperText: 'Upload do arquivo ou informe o link',
            ),
          ],
        ),
      ),
    );
  }
}
