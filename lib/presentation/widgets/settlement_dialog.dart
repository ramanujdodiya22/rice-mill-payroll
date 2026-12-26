import 'package:flutter/material.dart';

import '../../core/utils/currency_formatter.dart';
import '../../core/utils/date_utils.dart';
import '../../domain/entities/enums.dart';
import '../../domain/entities/payroll_models.dart';

class SettlementInput {
  final int paidAmountPaise;
  final String paymentDate;
  final PaymentMethod paymentMethod;
  final String? remarks;

  const SettlementInput({
    required this.paidAmountPaise,
    required this.paymentDate,
    required this.paymentMethod,
    this.remarks,
  });
}

Future<SettlementInput?> showSettlementDialog(
  BuildContext context, {
  required PayrollSummaryRow row,
  required String currencySymbol,
}) async {
  final amountController = TextEditingController(
    text: CurrencyFormatter.paiseToDecimalString(
      row.netPayablePaise > 0 ? row.netPayablePaise : 0,
    ),
  );
  final remarksController = TextEditingController();
  var paymentDate = AppDateUtils.todayIso();
  var method = PaymentMethod.cash;
  String? errorText;

  return showDialog<SettlementInput>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: Text('Record Settlement — ${row.worker.name}'),
        content: SizedBox(
          width: 460,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  children: [
                    _kv('Period', '${row.fromDate} to ${row.toDate}'),
                    _kv(
                      'Unsettled Gross',
                      CurrencyFormatter.formatPaise(
                        row.grossEarningsPaise,
                        symbol: currencySymbol,
                      ),
                    ),
                    _kv(
                      'Prior Carry-Forward',
                      CurrencyFormatter.formatPaise(
                        row.priorCarryForwardPaise,
                        symbol: currencySymbol,
                      ),
                    ),
                    const Divider(),
                    _kv(
                      'Net Payable',
                      CurrencyFormatter.formatPaise(
                        row.netPayablePaise,
                        symbol: currencySymbol,
                      ),
                      bold: true,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: amountController,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Amount Paid ($currencySymbol) *',
                  errorText: errorText,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<PaymentMethod>(
                      value: method,
                      decoration: const InputDecoration(
                        labelText: 'Payment Method',
                      ),
                      items: PaymentMethod.values
                          .map(
                            (m) => DropdownMenuItem(
                              value: m,
                              child: Text(m.label),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => method = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.calendar_today, size: 16),
                      label: Text(AppDateUtils.formatDisplay(paymentDate)),
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: AppDateUtils.parseIsoDate(paymentDate),
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null) {
                          setState(
                            () => paymentDate = AppDateUtils.toIsoDate(picked),
                          );
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: remarksController,
                decoration: const InputDecoration(
                  labelText: 'Remarks (Optional)',
                  hintText: 'e.g., Paid in cash, receipt #102',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(null),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            icon: const Icon(Icons.check_circle_outline),
            label: const Text('Confirm Settlement'),
            onPressed: () {
              final paise = CurrencyFormatter.tryParseRupeesToPaise(
                amountController.text,
              );
              if (paise == null || paise < 0) {
                setState(() => errorText = 'Enter a valid non-negative amount.');
                return;
              }
              Navigator.of(ctx).pop(
                SettlementInput(
                  paidAmountPaise: paise,
                  paymentDate: paymentDate,
                  paymentMethod: method,
                  remarks: remarksController.text.trim().isEmpty
                      ? null
                      : remarksController.text.trim(),
                ),
              );
            },
          ),
        ],
      ),
    ),
  );
}

Widget _kv(String k, String v, {bool bold = false}) {
  final style = TextStyle(
    fontWeight: bold ? FontWeight.bold : FontWeight.normal,
    fontSize: bold ? 14 : 13,
  );
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(child: Text(k, style: style)),
        const SizedBox(width: 12),
        Flexible(child: Text(v, style: style, textAlign: TextAlign.end)),
      ],
    ),
  );
}
