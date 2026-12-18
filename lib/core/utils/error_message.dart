/// Converts exceptions thrown by repositories into short Indonesian messages.
library;

String friendlyErrorMessage(Object error) {
  var message = error.toString();
  const prefixes = [
    'Invalid argument(s): ',
    'Invalid argument (',
    'Bad state: ',
    'StateError: ',
    'ArgumentError: ',
    'Exception: ',
  ];
  for (final prefix in prefixes) {
    if (message.startsWith(prefix)) {
      message = message.substring(prefix.length);
      break;
    }
  }
  if (message.startsWith('Invalid argument')) {
    final colon = message.indexOf(': ');
    if (colon != -1) message = message.substring(colon + 2);
  }
  // ArgumentError.value appends ": value" — trim the raw value suffix.
  final valueMarker = message.indexOf(' (value:');
  if (valueMarker != -1) message = message.substring(0, valueMarker);
  final trimmed = message.trim();
  return trimmed.isEmpty ? 'Terjadi kesalahan. Silakan coba lagi.' : trimmed;
}
