import 'package:flutter/material.dart';

import '../core/domain.dart';
import '../core/session.dart';
import '../shared/widgets.dart';

class WalletPaymentForm extends StatefulWidget {
  final String obligationId;
  final dynamic amountMinor;
  const WalletPaymentForm({
    super.key,
    required this.obligationId,
    required this.amountMinor,
  });
  @override
  State<WalletPaymentForm> createState() => _WalletPaymentFormState();
}

class _WalletPaymentFormState extends State<WalletPaymentForm> {
  Future<Json>? capabilities;
  String? gateway;
  final phone = TextEditingController(), cnic = TextEditingController();
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    capabilities ??= AppScope.of(context).api
        .edge('payments', {'action': 'capabilities'});
  }

  @override
  void dispose() {
    phone.dispose();
    cnic.dispose();
    super.dispose();
  }

  void retry() => setState(() {
    gateway = null;
    capabilities = AppScope.of(context).api
        .edge('payments', {'action': 'capabilities'});
  });
  @override
  Widget build(BuildContext context) => FutureBuilder<Json>(
    future: capabilities,
    builder: (context, state) {
      if (state.connectionState != ConnectionState.done) {
        return const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        );
      }
      if (state.hasError) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Info(friendlyError(state.error!), warning: true),
            OutlinedButton.icon(
              onPressed: retry,
              icon: const Icon(Icons.refresh),
              label: const Text('Check wallet availability'),
            ),
          ],
        );
      }
      final wallets = records(state.data?['gateways'])
          .where(
            (x) =>
                x['available'] == true &&
                ['jazzcash', 'easypaisa'].contains(x['provider']),
          )
          .toList();
      if (wallets.isEmpty) {
        return EmptyState(
          title: 'Wallet payments are unavailable',
          message: 'No wallet is configured for this environment yet. Your payment remains due and will be verified only after a successful bank transaction.',
          icon: Icons.account_balance_wallet_outlined,
          action: OutlinedButton.icon(
            onPressed: retry,
            icon: const Icon(Icons.refresh),
            label: const Text('Check again'),
          ),
        );
      }
      final selected = wallets.any((x) => x['provider'] == gateway)
          ? gateway!
          : '${wallets.first['provider']}';
      return SectionCard(
        title: 'Pay with your mobile wallet',
        children: [
          DropdownButtonFormField<String>(
            key: ValueKey(selected),
            initialValue: selected,
            decoration: const InputDecoration(labelText: 'Mobile wallet'),
            items: wallets
                .map(
                  (x) => DropdownMenuItem(
                    value: '${x['provider']}',
                    child: Text(label(x['provider'])),
                  ),
                )
                .toList(),
            onChanged: (value) => setState(() => gateway = value),
          ),
          TextField(
            controller: phone,
            keyboardType: TextInputType.phone,
            maxLength: 11,
            decoration: const InputDecoration(
              labelText: 'Wallet phone number',
              hintText: '03XXXXXXXXX',
            ),
          ),
          if (selected == 'jazzcash')
            TextField(
              controller: cnic,
              keyboardType: TextInputType.number,
              maxLength: 6,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Last six digits of wallet holder’s CNIC',
              ),
            ),
          const Info(
            'Enter your PIN or OTP only in your wallet’s secure prompt. Park N Charge does not ask for or store them.',
          ),
          TaskButton(
            label: 'Submit payment · ${money(widget.amountMinor)}',
            task: (id) async {
              if (!RegExp(r'^03[0-9]{9}$').hasMatch(phone.text.trim()))
                throw const FormatException(
                  'Enter an 11-digit wallet phone number beginning with 03.',
                );
              if (selected == 'jazzcash' &&
                  !RegExp(r'^[0-9]{6}$').hasMatch(cnic.text.trim()))
                throw const FormatException(
                  'Enter the last six digits of the wallet holder’s CNIC.',
                );
              final c = AppScope.of(context);
              final result = await c.api.edge('payments', {
                'action': 'initiate',
                'obligation_id': widget.obligationId,
                'provider': selected,
                'phone': phone.text.trim(),
                'cnic_last6': selected == 'jazzcash' ? cnic.text.trim() : '',
                'request_id': id,
              });
              if (!mounted) return;
              phone.clear();
              cnic.clear();
              c.changed();
              c.tell(stateText('${result['status']}'));
            },
          ),
        ],
      );
    },
  );
}
