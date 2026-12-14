import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:barber_osbao/packages/design_system/theme/theme_colors.dart';
import 'package:barber_osbao/packages/design_system/theme/app_breakpoints.dart';
import 'package:barber_osbao/packages/design_system/layouts/app_page.dart';
import 'package:barber_osbao/packages/design_system/layouts/app_section.dart';
import 'package:barber_osbao/packages/design_system/organisms/app_table.dart';
import 'package:barber_osbao/packages/design_system/molecules/app_filters.dart';
import 'package:barber_osbao/packages/design_system/atoms/app_avatar.dart';
import 'package:barber_osbao/packages/design_system/atoms/app_badge.dart';
import 'package:barber_osbao/packages/design_system/atoms/app_button.dart';
import 'package:barber_osbao/packages/design_system/organisms/app_dialog.dart';
import 'package:barber_osbao/packages/design_system/molecules/app_search_bar.dart';
import 'package:barber_osbao/packages/core/shared/state/app_state.dart';
import 'package:barber_osbao/features/funcionarios/domain/models/funcionario.dart';
import 'package:barber_osbao/features/funcionarios/presentation/controllers/funcionarios_controller.dart';
import 'package:barber_osbao/features/funcionarios/presentation/widgets/funcionario_agenda_dialog.dart';
import 'package:barber_osbao/features/funcionarios/presentation/widgets/funcionario_form_dialog.dart';

class FuncionariosPage extends ConsumerStatefulWidget {
  const FuncionariosPage({super.key});

  @override
  ConsumerState<FuncionariosPage> createState() => _FuncionariosPageState();
}

class _FuncionariosPageState extends ConsumerState<FuncionariosPage> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _selectedStatus = 'Todos';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(funcionariosControllerProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isMobile = AppBreakpoints.isMobile(context);

    return AppPage(
      title: 'Funcionários',
      userName: 'Fábio Zvir',
      userAvatarUrl:
          'https://images.unsplash.com/photo-1534528741775-53994a69daeb?q=80&width=150',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Responsive toolbar
          if (isMobile) ...[
            AppSearchBar(
              controller: _searchController,
              placeholder:
                  'Pesquisar profissional por nome, cargo ou especialidade...',
              onChanged: (val) =>
                  setState(() => _searchQuery = val.toLowerCase()),
              onClear: () => setState(() => _searchQuery = ''),
            ),
            const SizedBox(height: 10),
            AppButton(
              label: 'Cadastrar Funcionário',
              icon: const Icon(Icons.add, size: 16),
              onPressed: () => _showFormDialog(context),
            ),
          ] else
            Row(
              children: [
                Expanded(
                  child: AppSearchBar(
                    controller: _searchController,
                    placeholder:
                        'Pesquisar profissional por nome, cargo ou especialidade...',
                    onChanged: (val) =>
                        setState(() => _searchQuery = val.toLowerCase()),
                    onClear: () => setState(() => _searchQuery = ''),
                  ),
                ),
                const SizedBox(width: 16),
                AppButton(
                  label: 'Cadastrar Funcionário',
                  icon: const Icon(Icons.add, size: 16),
                  onPressed: () => _showFormDialog(context),
                ),
              ],
            ),
          const SizedBox(height: 16),
          AppFilters(
            options: const ['Todos', 'Ativo', 'Inativo'],
            selectedOption: _selectedStatus,
            onSelected: (val) => setState(() => _selectedStatus = val),
          ),
          const SizedBox(height: 32),

          AppSection(
            title: 'Equipe de Profissionais',
            subtitle:
                'Lista de barbeiros, especialidades, horários e comissões',
            child: _buildContent(state, isDark),
          ),
        ],
      ),
    );
  }

  Widget _buildContent(AppState<List<Funcionario>> state, bool isDark) {
    if (state is AppLoading) {
      return const Padding(
        padding: EdgeInsets.all(40.0),
        child: Center(
          child: CircularProgressIndicator(color: ThemeColors.primary),
        ),
      );
    }

    if (state is AppError) {
      return Padding(
        padding: const EdgeInsets.all(40.0),
        child: Center(
          child: Text(
            'Erro: ${(state as AppError).message}',
            style: const TextStyle(color: ThemeColors.danger),
          ),
        ),
      );
    }

    final data = state.data ?? [];
    if (state is AppEmpty || data.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(40),
        alignment: Alignment.center,
        child: Text(
          'Nenhum profissional cadastrado.',
          style: TextStyle(color: isDark ? Colors.white30 : Colors.grey),
        ),
      );
    }

    final filtered = data.where((f) {
      final matchesSearch =
          f.name.toLowerCase().contains(_searchQuery) ||
          f.cargo.toLowerCase().contains(_searchQuery) ||
          f.specialties.any((s) => s.toLowerCase().contains(_searchQuery));

      final matchesStatus =
          _selectedStatus == 'Todos' ||
          (_selectedStatus == 'Ativo' && f.status) ||
          (_selectedStatus == 'Inativo' && !f.status);

      return matchesSearch && matchesStatus;
    }).toList();

    if (filtered.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(40),
        alignment: Alignment.center,
        child: Text(
          'Nenhum profissional correspondente aos filtros.',
          style: TextStyle(color: isDark ? Colors.white30 : Colors.grey),
        ),
      );
    }

    return AppTable(
      minWidth: 960,
      columns: [
        AppTableColumn(label: 'BARBEIRO', flex: 3),
        AppTableColumn(label: 'CARGO', flex: 2),
        AppTableColumn(label: 'ESPECIALIDADES', flex: 3),
        AppTableColumn(label: 'COMISSÃO', width: 90),
        AppTableColumn(label: 'HORÁRIO', width: 110),
        AppTableColumn(label: 'AVALIAÇÃO', width: 90),
        AppTableColumn(label: 'STATUS', width: 120),
        AppTableColumn(label: 'AÇÕES', width: 130),
      ],
      rows: filtered.map((f) {
        return AppTableRow(
          cells: [
            Row(
              children: [
                AppAvatar(url: f.avatarUrl, name: f.name, size: 36),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        f.name,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        f.phone,
                        style: const TextStyle(
                          fontSize: 10,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Text(f.cargo),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: f.specialties.map((s) => AppBadge(label: s)).toList(),
            ),
            Text(
              '${(f.commissionRate * 100).toStringAsFixed(0)}%',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(f.horarioTrabalho, style: const TextStyle(fontSize: 12)),
                Text(
                  'Folga: ${f.folgas.join(", ")}',
                  style: const TextStyle(fontSize: 10, color: Colors.grey),
                ),
              ],
            ),
            Row(
              children: [
                const Icon(Icons.star, color: ThemeColors.primary, size: 14),
                const SizedBox(width: 4),
                Text(
                  f.rating.toString(),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            Transform.scale(
              scale: 0.75,
              child: Switch.adaptive(
                value: f.status,
                activeThumbColor: ThemeColors.primary,
                onChanged: (val) {
                  _showDeleteDialog(context, f);
                },
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  icon: const Icon(Icons.calendar_month, size: 18),
                  onPressed: () => _showAgendaDialog(context, f),
                  tooltip: 'Visualizar Agenda',
                ),
                const SizedBox(width: 4),
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  onPressed: () => _showFormDialog(context, f),
                  tooltip: 'Editar',
                ),
              ],
            ),
          ],
        );
      }).toList(),
    );
  }

  void _showFormDialog(BuildContext context, [Funcionario? employee]) {
    showDialog(
      context: context,
      builder: (ctx) => FuncionarioFormDialog(employee: employee),
    );
  }

  void _showDeleteDialog(BuildContext context, Funcionario employee) {
    final isCurrentlyActive = employee.status;

    AppConfirmDialog.show(
      context: context,
      title: isCurrentlyActive ? 'Inativar Funcionário' : 'Reativar Funcionário',
      message: isCurrentlyActive
          ? 'Tem certeza que deseja inativar o profissional da agenda? O histórico de atendimentos e comissões permanecerá intacto.'
          : 'Deseja reativar este profissional para voltar a receber agendamentos?',
      confirmLabel: isCurrentlyActive ? 'Inativar' : 'Reativar',
      confirmColor: isCurrentlyActive ? ThemeColors.warning : ThemeColors.success,
      confirmTextColor: isCurrentlyActive ? Colors.black : Colors.white,
      icon: isCurrentlyActive
          ? Icons.person_off_outlined
          : Icons.person_add_alt_1_outlined,
      iconColor: isCurrentlyActive ? ThemeColors.warning : ThemeColors.success,
      details: [
        MapEntry('Profissional', employee.name),
        MapEntry('Cargo', employee.cargo),
        if (employee.phone.isNotEmpty) MapEntry('Telefone', employee.phone),
        MapEntry('Comissão', '${(employee.commissionRate * 100).toStringAsFixed(0)}%'),
      ],
      onConfirm: () {
        ref
            .read(funcionariosControllerProvider.notifier)
            .editFuncionario(employee.copyWith(status: !isCurrentlyActive));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isCurrentlyActive
                  ? 'Profissional "${employee.name}" inativado com sucesso.'
                  : 'Profissional "${employee.name}" reativado.',
            ),
            backgroundColor: isCurrentlyActive
                ? Colors.orange.shade800
                : ThemeColors.success,
          ),
        );
      },
    );
  }

  void _showAgendaDialog(BuildContext context, Funcionario employee) {
    showDialog(
      context: context,
      builder: (ctx) => FuncionarioAgendaDialog(employee: employee),
    );
  }
}
