import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:barber_osbao/packages/design_system/theme/theme_colors.dart';
import 'package:barber_osbao/features/agenda/domain/models/agendamento.dart';
import 'package:barber_osbao/features/agenda/presentation/controllers/agenda_controller.dart';
import 'package:barber_osbao/features/financeiro/domain/models/transacao.dart';
import 'package:barber_osbao/features/financeiro/presentation/controllers/financeiro_controller.dart';
import 'package:barber_osbao/packages/core/utils/app_formatters.dart';

/// Confirma a conclusão do atendimento e, se marcado, lança a receita no caixa.
void showFinishAppointmentDialog(
  BuildContext context,
  WidgetRef ref,
  Agendamento apt,
) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  String selectedPaymentMethod = 'PIX';
  bool launchInCashRegister = true;

  showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        backgroundColor: isDark ? ThemeColors.darkSurface : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: ThemeColors.success.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_circle_outline,
                color: ThemeColors.success,
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Finalizar Atendimento',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.04)
                      : Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Cliente:',
                          style: TextStyle(color: Colors.grey, fontSize: 13),
                        ),
                        Text(
                          apt.clientName,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Serviço:',
                          style: TextStyle(color: Colors.grey, fontSize: 13),
                        ),
                        Flexible(
                          child: Text(
                            apt.services,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Total a Receber:',
                          style: TextStyle(color: Colors.grey, fontSize: 13),
                        ),
                        Text(
                          AppFormatters.formatCurrency(apt.price),
                          style: const TextStyle(
                            color: ThemeColors.success,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Forma de Pagamento:',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  'PIX',
                  'Dinheiro',
                  'Cartão Crédito',
                  'Cartão Débito',
                ].map((method) {
                  final isSel = selectedPaymentMethod == method;
                  return ChoiceChip(
                    label: Text(method),
                    selected: isSel,
                    selectedColor: ThemeColors.primary,
                    labelStyle: TextStyle(
                      color: isSel
                          ? Colors.black
                          : (isDark ? Colors.white70 : Colors.black87),
                      fontWeight:
                          isSel ? FontWeight.bold : FontWeight.normal,
                      fontSize: 12,
                    ),
                    onSelected: (selected) {
                      if (selected) {
                        setDialogState(() => selectedPaymentMethod = method);
                      }
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: launchInCashRegister,
                activeColor: ThemeColors.primary,
                title: const Text(
                  'Lançar no Caixa / Financeiro',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                ),
                subtitle: const Text(
                  'Gera receita de serviço automaticamente',
                  style: TextStyle(fontSize: 11, color: Colors.grey),
                ),
                onChanged: (val) {
                  setDialogState(() => launchInCashRegister = val ?? true);
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              'Voltar',
              style: TextStyle(
                color: isDark ? Colors.white70 : Colors.black54,
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: ThemeColors.success,
              padding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 10,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: () {
              ref
                  .read(agendaControllerProvider.notifier)
                  .updateStatus(apt.id, 'completed');

              if (launchInCashRegister) {
                final now = DateTime.now();
                final dateStr =
                    '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
                ref.read(transacoesControllerProvider.notifier).addTransacao(
                      TransacaoFinanceira(
                        id: '',
                        type: 'income',
                        description: '${apt.services} - ${apt.clientName}',
                        amount: apt.price,
                        category: 'Serviço',
                        date: dateStr,
                        paymentMethod: selectedPaymentMethod,
                        status: 'paid',
                      ),
                    );
              }

              Navigator.of(ctx).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    launchInCashRegister
                        ? 'Atendimento finalizado e ${AppFormatters.formatCurrency(apt.price)} ($selectedPaymentMethod) lançado no Caixa!'
                        : 'Atendimento marcado como finalizado!',
                  ),
                  backgroundColor: ThemeColors.success,
                ),
              );
            },
            child: const Text(
              'Finalizar & Concluir',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
