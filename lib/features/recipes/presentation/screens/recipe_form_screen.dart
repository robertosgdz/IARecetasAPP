import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/recipe_dto.dart';
import '../providers/recipe_providers.dart';
import '../widgets/collection_dialogs.dart';

/// Fila editable del formulario: un ingrediente (con cantidad) o un paso.
class _FormRow {
  final text = TextEditingController();
  final quantity = TextEditingController();
  final focus = FocusNode();

  void dispose() {
    text.dispose();
    quantity.dispose();
    focus.dispose();
  }
}

/// Formulario para escribir una receta a mano. Al guardar devuelve su ID.
class RecipeFormScreen extends ConsumerStatefulWidget {
  final String? initialCollectionId;

  const RecipeFormScreen({super.key, this.initialCollectionId});

  @override
  ConsumerState<RecipeFormScreen> createState() => _RecipeFormScreenState();
}

class _RecipeFormScreenState extends ConsumerState<RecipeFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _prepTime = TextEditingController();
  final _ingredients = [_FormRow()];
  final _steps = [_FormRow()];
  final _removedRows = <_FormRow>[]; // Se liberan al cerrar la pantalla
  late String? _collectionId = widget.initialCollectionId;
  bool _addToShoppingList = true;
  bool _isSaving = false;

  @override
  void dispose() {
    _title.dispose();
    _prepTime.dispose();
    for (final row in [..._ingredients, ..._steps, ..._removedRows]) {
      row.dispose();
    }
    super.dispose();
  }

  bool get _hasContent => [
        _title,
        _prepTime,
        for (final row in [..._ingredients, ..._steps]) ...[row.text, row.quantity],
      ].any((controller) => controller.text.trim().isNotEmpty);

  void _addRow(List<_FormRow> rows) {
    final row = _FormRow();
    setState(() => rows.add(row));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) row.focus.requestFocus();
    });
  }

  void _removeRow(List<_FormRow> rows, _FormRow row) {
    setState(() {
      rows.remove(row);
      _removedRows.add(row);
    });
  }

  Future<void> _confirmDiscard() async {
    final discard = !_hasContent ||
        (await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('¿Descartar la receta?'),
                content: const Text('Se perderá lo que has escrito.'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Seguir editando'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Descartar'),
                  ),
                ],
              ),
            ) ??
            false);
    if (discard && mounted) Navigator.pop(context);
  }

  Future<void> _save() async {
    if (_isSaving) return;
    if (!_formKey.currentState!.validate()) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Revisa los campos marcados en rojo.')));
      return;
    }
    setState(() => _isSaving = true);

    final ingredients = [
      for (final row in _ingredients)
        if (row.text.text.trim().isNotEmpty)
          RecipeIngredientDto(
            name: row.text.text.trim(),
            quantity: row.quantity.text.trim().isEmpty
                ? 'Cantidad no especificada'
                : row.quantity.text.trim(),
          ),
    ];
    final prepTime = _prepTime.text.trim();

    try {
      final id = await ref.read(databaseProvider).saveRecipeDtoAtomic(
            RecipeDto(
              title: _title.text.trim(),
              prepTime: prepTime.isEmpty ? null : prepTime,
              ingredients: ingredients,
              shoppingList: _addToShoppingList ? [for (final i in ingredients) i.name] : [],
              steps: [
                for (final row in _steps)
                  if (row.text.text.trim().isNotEmpty) row.text.text.trim(),
              ],
            ),
            collectionId: _collectionId,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      Navigator.pop(context, id);
    } catch (e) {
      debugPrint('Error guardando la receta: $e');
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo guardar la receta. Inténtalo de nuevo.'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Widget _sectionTitle(String text) => Padding(
        padding: const EdgeInsets.only(top: 28, bottom: 12),
        child: Text(text, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      );

  Widget _ingredientRow(int index, _FormRow row) {
    return Padding(
      key: ObjectKey(row),
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 3,
            child: TextFormField(
              controller: row.text,
              focusNode: row.focus,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: 'Ingrediente ${index + 1}',
                border: const OutlineInputBorder(),
              ),
              validator: (value) =>
                  (value ?? '').trim().isEmpty && row.quantity.text.trim().isNotEmpty
                      ? 'Falta el nombre'
                      : null,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: TextFormField(
              controller: row.quantity,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Cantidad',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close),
            tooltip: 'Quitar ingrediente ${index + 1}',
            onPressed: () => _removeRow(_ingredients, row),
          ),
        ],
      ),
    );
  }

  Widget _stepRow(int index, _FormRow row) {
    return Padding(
      key: ObjectKey(row),
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: TextFormField(
              controller: row.text,
              focusNode: row.focus,
              minLines: 2,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Paso ${index + 1}',
                alignLabelWithHint: true,
                border: const OutlineInputBorder(),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close),
            tooltip: 'Quitar paso ${index + 1}',
            onPressed: () => _removeRow(_steps, row),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final collections = ref.watch(collectionsProvider).value ?? [];
    final selectedCollection =
        collections.any((c) => c.id == _collectionId) ? _collectionId : null;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_isSaving) _confirmDiscard();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Nueva receta'),
          actions: [
            TextButton(
              onPressed: _isSaving ? null : _save,
              child: const Text('Guardar'),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: Form(
          key: _formKey,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            child: SafeArea(
              top: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: _title,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Nombre de la receta *',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) =>
                        (value ?? '').trim().isEmpty ? 'Escribe un nombre' : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _prepTime,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Tiempo de preparación',
                      hintText: 'Ej: 30 minutos',
                      prefixIcon: Icon(Icons.timer_outlined),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (collections.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Caja',
                        prefixIcon: Icon(Icons.folder_outlined),
                        border: OutlineInputBorder(),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String?>(
                          isExpanded: true,
                          isDense: true,
                          value: selectedCollection,
                          items: [
                            const DropdownMenuItem(value: null, child: Text('Sin caja')),
                            for (final c in collections)
                              DropdownMenuItem(
                                value: c.id,
                                child: Row(
                                  children: [
                                    Icon(Icons.circle,
                                        size: 12, color: parseCollectionColor(c.colorHex)),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(c.name, overflow: TextOverflow.ellipsis),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                          onChanged: (id) => setState(() => _collectionId = id),
                        ),
                      ),
                    ),
                  ],
                  _sectionTitle('Ingredientes'),
                  for (final (index, row) in _ingredients.indexed) _ingredientRow(index, row),
                  OutlinedButton.icon(
                    onPressed: () => _addRow(_ingredients),
                    icon: const Icon(Icons.add),
                    label: const Text('Añadir ingrediente'),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Añadirlos a la lista de la compra'),
                    value: _addToShoppingList,
                    onChanged: (value) => setState(() => _addToShoppingList = value),
                  ),
                  _sectionTitle('Preparación'),
                  for (final (index, row) in _steps.indexed) _stepRow(index, row),
                  OutlinedButton.icon(
                    onPressed: () => _addRow(_steps),
                    icon: const Icon(Icons.add),
                    label: const Text('Añadir paso'),
                  ),
                  const SizedBox(height: 28),
                  FilledButton.icon(
                    onPressed: _isSaving ? null : _save,
                    icon: const Icon(Icons.check),
                    label: const Text('Guardar receta'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
