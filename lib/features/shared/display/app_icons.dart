import 'package:material_ui/material_ui.dart';

import '../../../data/models/category.dart';
import '../../../data/models/quick_preset.dart';
import '../../../data/models/transaction_item.dart';
import '../../../data/models/wallet.dart';

/// Maps the Material Symbols keys stored in SQLite (`icon_key`) and UI icon
/// tokens to the closest bundled Material icon.
IconData appIcon(String key, {IconData fallback = Icons.category_rounded}) {
  switch (key) {
    case 'restaurant':
      return Icons.restaurant_rounded;
    case 'directions_car':
      return Icons.directions_car_rounded;
    case 'build':
      return Icons.build_rounded;
    case 'smartphone':
      return Icons.smartphone_rounded;
    case 'sports_esports':
      return Icons.sports_esports_rounded;
    case 'volunteer_activism':
      return Icons.volunteer_activism_rounded;
    case 'receipt_long':
      return Icons.receipt_long_rounded;
    case 'more_horiz':
      return Icons.more_horiz_rounded;
    case 'payments':
      return Icons.payments_rounded;
    case 'card_giftcard':
      return Icons.card_giftcard_rounded;
    case 'work':
      return Icons.work_rounded;
    case 'wallet':
    case 'account_balance_wallet':
      return Icons.account_balance_wallet_rounded;
    case 'savings':
      return Icons.savings_rounded;
    case 'shopping_bag':
      return Icons.shopping_bag_rounded;
    case 'qr_code_2':
      return Icons.qr_code_2_rounded;
    case 'local_parking':
      return Icons.local_parking_rounded;
    case 'local_gas_station':
      return Icons.local_gas_station_rounded;
    case 'local_cafe':
      return Icons.local_cafe_rounded;
    case 'tune':
      return Icons.tune_rounded;
    case 'receipt':
      return Icons.receipt_rounded;
    case 'swap_horiz':
      return Icons.swap_horiz_rounded;
    case 'south_west':
      return Icons.south_west_rounded;
    case 'category':
      return Icons.category_rounded;
    case 'bolt':
      return Icons.bolt_rounded;
    case 'account_balance':
    case 'bank':
      return Icons.account_balance_rounded;
    case 'credit_card':
      return Icons.credit_card_rounded;
    default:
      return fallback;
  }
}

/// Icon shown inside wallet tiles and the carousel.
IconData walletIcon(Wallet wallet) {
  return appIcon(
    wallet.iconKey,
    fallback: switch (wallet.group) {
      WalletGroup.cash => Icons.account_balance_wallet_rounded,
      WalletGroup.ewallet => Icons.wallet_rounded,
      WalletGroup.bank => Icons.account_balance_rounded,
    },
  );
}

/// Icon for a quick-log preset.
///
/// Well-known routine names (parkir, bensin, sodaqoh, kopi) get their familiar
/// glyph; everything else follows the preset's category icon.
IconData presetIcon(QuickPreset preset, Category? category) {
  final name = preset.name.toLowerCase();
  if (name.contains('parkir')) return Icons.local_parking_rounded;
  if (name.contains('bensin') || name.contains('bbm')) {
    return Icons.local_gas_station_rounded;
  }
  if (name.contains('sodaqoh') ||
      name.contains('sedekah') ||
      name.contains('donasi')) {
    return Icons.volunteer_activism_rounded;
  }
  if (name.contains('kopi') || name.contains('cafe')) {
    return Icons.local_cafe_rounded;
  }
  return appIcon(
    category?.iconKey ?? 'receipt_long',
    fallback: Icons.receipt_long_rounded,
  );
}

/// Icon tile glyph for a ledger entry.
IconData transactionIcon(TransactionItem tx, Category? category) {
  switch (tx.type) {
    case TransactionType.expense:
    case TransactionType.income:
      return appIcon(
        category?.iconKey ?? 'receipt_long',
        fallback: Icons.receipt_long_rounded,
      );
    case TransactionType.transfer:
      return Icons.swap_horiz_rounded;
    case TransactionType.reimburseOut:
      return appIcon(
        category?.iconKey ?? 'receipt_long',
        fallback: Icons.receipt_rounded,
      );
    case TransactionType.reimburseIn:
      return Icons.check_circle_rounded;
    case TransactionType.adjustment:
      return Icons.tune_rounded;
  }
}
