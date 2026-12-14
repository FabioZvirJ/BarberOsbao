import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:barber_osbao/packages/design_system/theme/theme_colors.dart';
import 'package:barber_osbao/packages/design_system/atoms/app_avatar.dart';
import 'package:barber_osbao/packages/design_system/organisms/app_dialog.dart';
import 'package:barber_osbao/packages/core/utils/app_formatters.dart';
import 'package:barber_osbao/features/agenda/presentation/controllers/agenda_controller.dart';
import 'package:barber_osbao/features/funcionarios/domain/models/funcionario.dart';

class FuncionarioAgendaDialog extends ConsumerStatefulWidget {
  final Funcionario employee;

  const FuncionarioAgendaDialog({super.key, required this.employee});

  @override
  ConsumerState<FuncionarioAgendaDialog> createState() =>
      _FuncionarioAgendaDialogState();
}

class _FuncionarioAgendaDialogState
    extends ConsumerState<FuncionarioAgendaDialog> {
  String _selectedRange = 'Hoje'; // 'Hoje' or '7 Dias'

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final agendaState = ref.watch(agendaControllerProvider);
    final allApts = agendaState.data ?? [];

    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final todayEnd = DateTime(now.year, now.month, now.day, 23, 59, 59);
    final weekEnd =
        todayStart.add(const Duration(days: 7, hours: 23, minutes: 59));

    final employeeApts = allApts.where((a) {
      final matchesBarber =
          a.barberName.trim().toLowerCase() ==
          widget.employee.name.trim().toLowerCase();
      if (!matchesBarber) return false;
      if (_selectedRange == 'Hoje') {
        return a.dateTime.isAfter(
              todayStart.subtract(const Duration(seconds: 1)),
            ) &&
            a.dateTime.isBefore(todayEnd);
      } else {
        return a.dateTime.isAfter(
              todayStart.subtract(const Duration(seconds: 1)),
            ) &&
            a.dateTime.isBefore(weekEnd);
      }
    }).toList()
      ..sort((a, b) => a.dateTime.compareTo(b.dateTime));

    return AppResponsiveDialog(
      title: 'Agenda de ${widget.employee.name}',
      subtitle:
          '${widget.employee.cargo} • ${widget.employee.horarioTrabalho.isNotEmpty ? widget.employee.horarioTrabalho : "Horário padrão"}',
      maxWidth: 580,
      actions: [
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: ThemeColors.primary,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(
            'Fechar',
            style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
          ),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppAvatar(
                url: widget.employee.avatarUrl,
                name: widget.employee.name,
                size: 44,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.employee.name,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    Text(
                      'Horário: ${widget.employee.horarioTrabalho.isNotEmpty ? widget.employee.horarioTrabalho : "Padrão"} • Folgas: ${widget.employee.folgas.join(", ")}',
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // Filter Tabs (Hoje vs Próximos 7 Dias)
          Row(
            children: [
              ChoiceChip(
                label: const Text('Hoje'),
                selected: _selectedRange == 'Hoje',
                onSelected: (val) {
                  if (val) setState(() => _selectedRange = 'Hoje');
                },
                selectedColor: ThemeColors.primary,
                labelStyle: TextStyle(
                  color: _selectedRange == 'Hoje'
                      ? Colors.black
                      : (isDark ? Colors.white70 : Colors.black87),
                  fontWeight: _selectedRange == 'Hoje'
                      ? FontWeight.bold
                      : FontWeight.normal,
                ),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: const Text('Próximos 7 Dias'),
                selected: _selectedRange == '7 Dias',
                onSelected: (val) {
                  if (val) setState(() => _selectedRange = '7 Dias');
                },
                selectedColor: ThemeColors.primary,
                labelStyle: TextStyle(
                  color: _selectedRange == '7 Dias'
                      ? Colors.black
                      : (isDark ? Colors.white70 : Colors.black87),
                  fontWeight: _selectedRange == '7 Dias'
                      ? FontWeight.bold
                      : FontWeight.normal,
                ),
              ),
              const Spacer(),
              Text(
                '${employeeApts.length} atendimento(s)',
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (employeeApts.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.02)
                    : Colors.grey.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isDark ? ThemeColors.darkBorder : Colors.grey.shade200,
                ),
              ),
              child: Column(
                children: [
                  Icon(
                    Icons.calendar_today_outlined,
                    size: 36,
                    color: isDark ? Colors.white24 : Colors.black26,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _selectedRange == 'Hoje'
                        ? 'Nenhum agendamento para hoje.'
                        : 'Nenhum agendamento para os próximos 7 dias.',
                    style: TextStyle(
                      color: isDark ? Colors.white38 : Colors.grey.shade600,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 300),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: employeeApts.length,
                separatorBuilder: (_, _) => Divider(
                  height: 1,
                  color: isDark ? Colors.white10 : Colors.grey.shade200,
                ),
                itemBuilder: (context, index) {
                  final apt = employeeApts[index];
                  final isCompleted =
                      apt.status == 'Concluído' || apt.status == 'completed';
                  final isCanceled =
                      apt.status == 'Cancelado' || apt.status == 'canceled';
                  final statusColor = isCompleted
                      ? ThemeColors.success
                      : (isCanceled ? ThemeColors.danger : ThemeColors.primary);

                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: ThemeColors.primary.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        AppFormatters.formatTime(apt.dateTime),
                        style: const TextStyle(
                          color: ThemeColors.primary,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    title: Text(
                      apt.clientName,
                      style: TextStyle(
                        color: isDark ? Colors.white : Colors.black87,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    subtitle: Text(
                      '${apt.serviceName} • ${AppFormatters.formatDate(apt.dateTime)}',
                      style: const TextStyle(color: Colors.grey, fontSize: 11),
                    ),
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          AppFormatters.formatCurrency(apt.price),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                        Text(
                          apt.status,
                          style: TextStyle(
                            color: statusColor,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
