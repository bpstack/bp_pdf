import 'dart:io';

/// Text shown to the user for [error], without Dart's own prefixes
/// ("Bad state: ...") or raw OS error dumps.
String userMessage(Object error) => switch (error) {
      StateError(:final message) => message,
      FileSystemException() => 'No se pudo acceder al archivo. Comprueba que no '
          'esté abierto en otro programa y que tienes permiso.',
      _ => error.toString(),
    };
