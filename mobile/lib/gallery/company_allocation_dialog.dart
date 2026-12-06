import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:immich_mobile/generated/translations.g.dart';

// Limits are integer bytes on the wire. A binary unit has a terminating decimal expansion.
enum _Unit {
  mb(20, 'MB'),
  gb(30, 'GB');

  const _Unit(this.exponent, this.label);
  final int exponent;
  final String label;

  String format(int bytes) {
    final digits = (BigInt.from(bytes) * BigInt.from(5).pow(exponent)).toString().padLeft(exponent + 1, '0');
    final split = digits.length - exponent;
    final decimal = digits.substring(split).replaceFirst(RegExp(r'0+$'), '');
    return digits.substring(0, split) + (decimal.isEmpty ? '' : '.$decimal');
  }

  int? parse(String input) {
    final text = input.trim().replaceAll(',', '.');
    if (text.length > 64 || !RegExp(r'^(?:[0-9]+\.?[0-9]*|\.[0-9]+)$').hasMatch(text)) {
      return null;
    }
    final decimal = text.indexOf('.');
    final scale = decimal < 0 ? BigInt.one : BigInt.from(10).pow(text.length - decimal - 1);
    final value = BigInt.parse(text.replaceAll('.', '')) << exponent;
    final rounded = (value + (scale >> 1)) ~/ scale;
    return rounded > BigInt.from(9007199254740991) ? null : rounded.toInt();
  }
}

class CompanyAllocationDialog extends HookWidget {
  const CompanyAllocationDialog({super.key, required this.name, required this.limitBytes, required this.usedBytes});

  final String name;
  final int limitBytes;
  final int usedBytes;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final unit = useState(limitBytes > 0 && limitBytes < 1 << 30 ? _Unit.mb : _Unit.gb);
    final amount = useTextEditingController(text: unit.value.format(limitBytes));
    useListenable(amount);
    final bytes = unit.value.parse(amount.text);
    return AlertDialog(
      title: Text(name),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            controller: amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: t.snphotos_org_allowance),
          ),
          DropdownButtonFormField<_Unit>(
            initialValue: unit.value,
            decoration: InputDecoration(labelText: t.snphotos_org_allowance_unit),
            items: [for (final item in _Unit.values) DropdownMenuItem(value: item, child: Text(item.label))],
            onChanged: (next) {
              if (next == null) {
                return;
              }
              unit.value = next;
              if (bytes != null) {
                amount.text = next.format(bytes);
              }
            },
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancel)),
        FilledButton(
          onPressed: bytes == null || bytes < usedBytes ? null : () => Navigator.pop(context, bytes),
          child: Text(t.save),
        ),
      ],
    );
  }
}
