String? _slot;

/// What [writeImportSlot] last wrote, or null.
String? readImportSlot() => _slot;

/// Keeps [value]; null empties the slot.
void writeImportSlot(String? value) => _slot = value;
