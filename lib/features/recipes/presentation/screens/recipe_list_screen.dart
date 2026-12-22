import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/app_exceptions.dart';
import '../../../video_importer/data/audio_extractor_service.dart';
import '../../../video_importer/data/gemini_recipe_service.dart';
import '../../../video_importer/data/video_picker_service.dart';
import '../../data/database/app_database.dart';
import '../../data/models/recipe_dto.dart';
import '../../data/services/recipe_image_service.dart';
import '../../domain/recipe_text.dart';
import '../providers/recipe_providers.dart';
import '../widgets/collapsible_fab.dart';
import '../widgets/collection_dialogs.dart';
import '../widgets/recipe_thumbnail.dart';
import 'recipe_detail_screen.dart';
import 'recipe_form_screen.dart';

class RecipeListScreen extends ConsumerStatefulWidget {
  const RecipeListScreen({super.key});

  @override
  ConsumerState<RecipeListScreen> createState() => _RecipeListScreenState();
}

class _RecipeListScreenState extends ConsumerState<RecipeListScreen> {
  bool _isProcessing = false;
  String _statusMessage = '';
  bool _isSearching = false;
  bool _isFabExtended = true;
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _setQuery(String query) {
    setState(() {}); // Actualiza el botón de borrar
    ref.read(searchQueryProvider.notifier).set(query);
  }

  void _closeSearch() {
    _searchController.clear();
    _isSearching = false;
    _setQuery('');
  }

  // Al bajar por la lista el botón se encoge para no tapar recetas
  bool _onScroll(UserScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;
    final extended = switch (notification.direction) {
      ScrollDirection.reverse => false,
      ScrollDirection.forward => true,
      ScrollDirection.idle => _isFabExtended,
    };
    if (extended != _isFabExtended) setState(() => _isFabExtended = extended);
    return false;
  }

  /// Abre el formulario manual y, al guardar, muestra la receta creada
  Future<void> _openRecipeForm() async {
    final id = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => RecipeFormScreen(
          initialCollectionId: ref.read(selectedCollectionIdProvider),
        ),
      ),
    );
    if (id == null || !mounted) return;
    final recipe = await ref.read(databaseProvider).getRecipeById(id);
    if (recipe == null || !mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => RecipeDetailScreen(recipe: recipe)),
    );
  }

  /// Abre el menú inferior para elegir cómo añadir la receta (vídeo, YouTube o a mano)
  void _showSourceSelectionSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 16, left: 16, right: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  '¿Cómo quieres añadir la receta?',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.deepOrange.shade50,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.video_library, color: Colors.deepOrange),
                  ),
                  title: const Text('Vídeo corto descargado', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text('La IA la extrae de Reels, TikToks o clips guardados'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    Navigator.pop(ctx);
                    _handleImportGalleryVideo();
                  },
                ),
                const Divider(),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.play_circle_fill, color: Colors.red),
                  ),
                  title: const Text('Enlace de YouTube', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text('La IA la extrae de vídeos o Shorts con su enlace'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    Navigator.pop(ctx);
                    _showYouTubeUrlDialog();
                  },
                ),
                const Divider(),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.edit_note, color: Colors.blue),
                  ),
                  title: const Text('Escribirla yo', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text('Rellena un formulario con tu propia receta'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    Navigator.pop(ctx);
                    _openRecipeForm();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Diálogo emergente para pegar el enlace de YouTube
  void _showYouTubeUrlDialog() {
    final urlController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.play_circle_fill, color: Colors.red, size: 28),
            SizedBox(width: 8),
            Text('Enlace de YouTube'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Pega la URL del vídeo o Short de YouTube. Si contiene varias recetas, podrás revisarlas y elegir cuáles guardar.',
              style: TextStyle(fontSize: 13, color: Colors.black87),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: urlController,
              autofocus: true,
              decoration: InputDecoration(
                hintText: 'https://youtu.be/... o youtube.com/...',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.paste),
                  tooltip: 'Pegar del portapapeles',
                  onPressed: () async {
                    final data = await Clipboard.getData('text/plain');
                    if (data?.text != null) {
                      urlController.text = data!.text!.trim();
                    }
                  },
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton.icon(
            onPressed: () {
              final url = urlController.text.trim();
              if (url.isNotEmpty) {
                Navigator.pop(ctx);
                _handleImportYouTube(url);
              }
            },
            icon: const Icon(Icons.auto_awesome),
            label: const Text('Analizar'),
          ),
        ],
      ),
    );
  }

  /// Flujo para vídeos locales de la galería (comprime audio y guarda directamente)
  Future<void> _handleImportGalleryVideo() async {
    if (_isProcessing) return;

    final picker = VideoPickerService();
    final extractor = AudioExtractorService();
    final gemini = GeminiRecipeService();

    File? videoFile;
    File? audioFile;

    setState(() {
      _isProcessing = true;
      _statusMessage = 'Seleccionando vídeo...';
    });

    try {
      videoFile = await picker.pickVideoFromGallery();
      if (videoFile == null) return;

      if (mounted) {
        setState(() => _statusMessage = 'Extrayendo audio...');
      }

      audioFile = await extractor.extractAudio(videoFile);

      if (mounted) {
        setState(() => _statusMessage = 'Analizando con IA...');
      }

      final recipeDto = await gemini.extractRecipeFromAudio(audioFile);
      if (mounted) {
        setState(() => _statusMessage = 'Guardando receta...');
      }

      final db = ref.read(databaseProvider);
      final currentCollectionId = ref.read(selectedCollectionIdProvider);
      await db.saveRecipeDtoAtomic(
        recipeDto,
        collectionId: currentCollectionId,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.green.shade700,
            content: Text('¡Receta "${recipeDto.title}" guardada con éxito!'),
          ),
        );
      }
    } on AppException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.message),
            backgroundColor: Colors.orange.shade800,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error inesperado: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      // El audio y la copia temporal del vídeo ya no hacen falta
      await AudioExtractorService.deleteTempFile(audioFile);
      await AudioExtractorService.deleteTempFile(videoFile);
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _statusMessage = '';
        });
      }
    }
  }

  /// Flujo para enlaces de YouTube: analiza el vídeo y muestra el popup de confirmación
  Future<void> _handleImportYouTube(String url) async {
    if (_isProcessing) return;

    setState(() {
      _isProcessing = true;
      _statusMessage = 'Analizando vídeo de YouTube con Gemini...';
    });

    try {
      final gemini = GeminiRecipeService();
      final recipes = await gemini.extractRecipesFromYouTube(url);

      if (!mounted) return;

      setState(() {
        _isProcessing = false;
        _statusMessage = '';
      });

      _showRecipesSelectionDialog(recipes);
    } on AppException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.message),
            backgroundColor: Colors.orange.shade800,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error inesperado: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _statusMessage = '';
        });
      }
    }
  }

  /// Modal de previsualización y confirmación para elegir qué recetas guardar
  void _showRecipesSelectionDialog(List<RecipeDto> recipes, {String? defaultImageUrl}) {
    if (recipes.isEmpty) return;

    final selectedIndices = List<bool>.filled(recipes.length, true);
    final collections = ref.read(collectionsProvider).value ?? [];
    String? targetCollectionId = ref.read(selectedCollectionIdProvider);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final selectedCount = selectedIndices.where((s) => s).length;

            return SafeArea(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.85,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.playlist_add_check, color: Colors.deepOrange, size: 28),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  recipes.length == 1
                                      ? 'Receta detectada'
                                      : '${recipes.length} Recetas encontradas',
                                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                                ),
                                Text(
                                  recipes.length == 1
                                      ? 'Revisa el resumen antes de guardarla:'
                                      : 'Selecciona las que deseas guardar en tus recetas:',
                                  style: const TextStyle(fontSize: 13, color: Colors.grey),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (collections.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            children: [
                              const Icon(Icons.folder_outlined, size: 20, color: Colors.grey),
                              const SizedBox(width: 8),
                              const Text(
                                'Guardar en caja:',
                                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: DropdownButton<String?>(
                                  isExpanded: true,
                                  isDense: true,
                                  value: targetCollectionId,
                                  underline: Container(height: 1, color: Colors.grey.shade400),
                                  items: [
                                    const DropdownMenuItem<String?>(
                                      value: null,
                                      child: Text('Sin caja'),
                                    ),
                                    ...collections.map((col) {
                                      final colColor = parseCollectionColor(col.colorHex);
                                      return DropdownMenuItem<String?>(
                                        value: col.id,
                                        child: Row(
                                          children: [
                                            Container(
                                              width: 12,
                                              height: 12,
                                              decoration: BoxDecoration(
                                                color: colColor,
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Flexible(
                                              child: Text(
                                                col.name,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    }),
                                  ],
                                  onChanged: (val) {
                                    setModalState(() {
                                      targetCollectionId = val;
                                    });
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      const Divider(),
                      Flexible(
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: recipes.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final recipe = recipes[index];
                            final isSelected = selectedIndices[index];

                            return Card(
                              elevation: isSelected ? 2 : 0,
                              color: isSelected
                                  ? Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.2)
                                  : Colors.grey.shade100,
                              shape: RoundedRectangleBorder(
                                side: BorderSide(
                                  color: isSelected
                                      ? Theme.of(context).colorScheme.primary
                                      : Colors.grey.shade300,
                                  width: isSelected ? 1.5 : 1,
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: CheckboxListTile(
                                value: isSelected,
                                onChanged: (val) {
                                  setModalState(() {
                                    selectedIndices[index] = val ?? false;
                                  });
                                },
                                secondary: RecipeThumbnail(
                                  imageUrl: recipe.imageUrl,
                                  recipeTitle: recipe.title,
                                  width: 44,
                                  height: 44,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                title: Text(
                                  recipe.title,
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                ),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const SizedBox(height: 4),
                                    if (recipe.prepTime != null && recipe.prepTime!.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(bottom: 2),
                                        child: Row(
                                          children: [
                                            const Icon(Icons.timer_outlined, size: 14, color: Colors.grey),
                                            const SizedBox(width: 4),
                                            Text(
                                              recipe.prepTime!,
                                              style: const TextStyle(fontSize: 12, color: Colors.grey),
                                            ),
                                          ],
                                        ),
                                      ),
                                    Text(
                                      '${recipe.ingredients.length} ingredientes • ${recipe.steps.length} pasos',
                                      style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                                    ),
                                    if (recipe.ingredients.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        recipe.ingredients.take(4).map((i) => i.name).join(', ') +
                                            (recipe.ingredients.length > 4 ? '...' : ''),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontStyle: FontStyle.italic,
                                          color: Colors.grey.shade600,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: const Text('Descartar'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: FilledButton.icon(
                              onPressed: selectedCount == 0
                                  ? null
                                  : () async {
                                      Navigator.pop(ctx);
                                      final toSave = [
                                        for (int i = 0; i < recipes.length; i++)
                                          if (selectedIndices[i]) recipes[i],
                                      ];
                                      await _saveImportedRecipes(
                                        toSave,
                                        collectionId: targetCollectionId,
                                        defaultImageUrl: defaultImageUrl,
                                      );
                                    },
                              icon: const Icon(Icons.save_alt),
                              label: Text('Guardar ($selectedCount)'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  /// Guarda de forma atómica en Drift las recetas seleccionadas
  Future<void> _saveImportedRecipes(
    List<RecipeDto> recipesToSave, {
    String? collectionId,
    String? defaultImageUrl,
  }) async {
    if (recipesToSave.isEmpty) return;

    setState(() {
      _isProcessing = true;
      _statusMessage = 'Guardando ${recipesToSave.length} receta(s)...';
    });

    try {
      final db = ref.read(databaseProvider);
      await db.saveRecipesListAtomic(
        recipesToSave,
        collectionId: collectionId,
        defaultImageUrl: defaultImageUrl,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.green.shade700,
            content: Text(
              recipesToSave.length == 1
                  ? '¡Receta "${recipesToSave.first.title}" guardada con éxito!'
                  : '¡${recipesToSave.length} recetas guardadas con éxito!',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al guardar: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _statusMessage = '';
        });
      }
    }
  }

  /// Opciones para una caja de colección (editar o eliminar)
  void _showCollectionOptionsSheet(
    BuildContext context,
    WidgetRef ref,
    CollectionsTableData collection,
  ) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final colColor = parseCollectionColor(collection.colorHex);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: colColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  title: Text(
                    collection.name,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                  ),
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.edit_outlined),
                  title: const Text('Editar nombre y color'),
                  onTap: () {
                    Navigator.pop(ctx);
                    showCreateOrEditCollectionDialog(context, ref, collectionToEdit: collection);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.delete_outline, color: Colors.red),
                  title: const Text('Eliminar caja', style: TextStyle(color: Colors.red)),
                  onTap: () {
                    Navigator.pop(ctx);
                    showDeleteCollectionDialog(context, ref, collection);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final recipesAsync = ref.watch(visibleRecipesProvider);
    final searchQuery = ref.watch(searchQueryProvider).trim();
    final collectionsAsync = ref.watch(collectionsProvider);
    final selectedCollectionId = ref.watch(selectedCollectionIdProvider);

    return PopScope(
      // El botón atrás cierra primero el buscador
      canPop: !_isSearching,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _closeSearch();
      },
      child: Scaffold(
      appBar: AppBar(
        leading: _isSearching
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                tooltip: 'Cerrar búsqueda',
                onPressed: _closeSearch,
              )
            : null,
        title: _isSearching
            ? TextField(
                controller: _searchController,
                autofocus: true,
                textInputAction: TextInputAction.search,
                decoration: const InputDecoration(
                  hintText: 'Receta o ingrediente...',
                  border: InputBorder.none,
                ),
                onChanged: _setQuery,
              )
            : const Text('Mis Recetas'),
        actions: [
          if (!_isSearching)
            IconButton(
              icon: const Icon(Icons.search),
              tooltip: 'Buscar',
              onPressed: () => setState(() => _isSearching = true),
            )
          else if (_searchController.text.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.close),
              tooltip: 'Borrar búsqueda',
              onPressed: () {
                _searchController.clear();
                _setQuery('');
              },
            ),
        ],
      ),
      body: Column(
        children: [
              // Barra superior horizontal de Cajas / Colecciones
              Container(
                height: 52,
                color: Theme.of(context).colorScheme.surface,
                child: collectionsAsync.when(
                  data: (collections) {
                    return ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      children: [
                        // Chip "Todas"
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: const Text('Todas'),
                            selected: selectedCollectionId == null,
                            onSelected: (_) {
                              ref.read(selectedCollectionIdProvider.notifier).select(null);
                            },
                          ),
                        ),
                        // Chips de cada colección / caja
                        ...collections.map((col) {
                          final isSelected = selectedCollectionId == col.id;
                          final colColor = parseCollectionColor(col.colorHex);
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: GestureDetector(
                              onLongPress: () {
                                _showCollectionOptionsSheet(context, ref, col);
                              },
                              child: FilterChip(
                                avatar: Container(
                                  width: 14,
                                  height: 14,
                                  decoration: BoxDecoration(
                                    color: colColor,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                label: Text(col.name),
                                selected: isSelected,
                                selectedColor: colColor.withValues(alpha: 0.2),
                                checkmarkColor: colColor,
                                labelStyle: TextStyle(
                                  color: isSelected ? colColor : null,
                                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                ),
                                onSelected: (val) {
                                  ref
                                      .read(selectedCollectionIdProvider.notifier)
                                      .select(val ? col.id : null);
                                },
                              ),
                            ),
                          );
                        }),
                        // Botón "+ Nueva caja"
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ActionChip(
                            avatar: const Icon(Icons.add, size: 18),
                            label: const Text('Nueva caja'),
                            onPressed: () {
                              showCreateOrEditCollectionDialog(context, ref);
                            },
                          ),
                        ),
                      ],
                    );
                  },
                  loading: () => const SizedBox.shrink(),
                  error: (_, _) => const SizedBox.shrink(),
                ),
              ),
              const Divider(height: 1),

              // Contenido principal de recetas
              Expanded(
                child: recipesAsync.when(
                  data: (recipes) {
                    final collections = collectionsAsync.value ?? [];
                    if (recipes.isEmpty && searchQuery.isNotEmpty) {
                      return Center(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.search_off, size: 48, color: Colors.grey.shade400),
                              const SizedBox(height: 12),
                              Text(
                                'No hay recetas con "$searchQuery"',
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                              ),
                              if (selectedCollectionId != null) ...[
                                const SizedBox(height: 16),
                                OutlinedButton(
                                  onPressed: () {
                                    ref.read(selectedCollectionIdProvider.notifier).select(null);
                                  },
                                  child: const Text('Buscar en todas las cajas'),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    }
                    if (recipes.isEmpty) {
                      if (selectedCollectionId != null) {
                        final currentName = collections
                            .where((c) => c.id == selectedCollectionId)
                            .map((c) => c.name)
                            .firstOrNull;
                        return Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.folder_open, size: 48, color: Colors.grey.shade400),
                              const SizedBox(height: 12),
                              Text(
                                currentName != null
                                    ? 'No hay recetas en "$currentName"'
                                    : 'No hay recetas en esta caja',
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'Puedes asignar recetas existentes o crear nuevas.',
                                style: TextStyle(color: Colors.grey, fontSize: 13),
                              ),
                              const SizedBox(height: 16),
                              OutlinedButton(
                                onPressed: () {
                                  ref.read(selectedCollectionIdProvider.notifier).select(null);
                                },
                                child: const Text('Ver todas las recetas'),
                              ),
                            ],
                          ),
                        );
                      }
                      return const Center(
                        child: Text(
                          'No tienes recetas guardadas aún.\nPulsa el botón para añadir la primera.',
                          textAlign: TextAlign.center,
                        ),
                      );
                    }

                    return NotificationListener<UserScrollNotification>(
                      onNotification: _onScroll,
                      child: ListView.builder(
                      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.only(bottom: 96), // Hueco para el botón
                      itemCount: recipes.length,
                      itemBuilder: (context, index) {
                        final recipe = recipes[index];
                        final assignedCol = recipe.collectionId != null
                            ? collections.where((c) => c.id == recipe.collectionId).firstOrNull
                            : null;

                        return Dismissible(
                          key: Key(recipe.id),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            color: Colors.red,
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            child: const Icon(Icons.delete, color: Colors.white),
                          ),
                          confirmDismiss: (_) async {
                            return await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: const Text('¿Eliminar receta?'),
                                content: Text('Se borrará permanentemente "${recipe.title}".'),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx, false),
                                    child: const Text('Cancelar'),
                                  ),
                                  FilledButton(
                                    style: FilledButton.styleFrom(backgroundColor: Colors.red),
                                    onPressed: () => Navigator.pop(ctx, true),
                                    child: const Text('Eliminar'),
                                  ),
                                ],
                              ),
                            );
                          },
                          onDismissed: (_) {
                            RecipeImageService.deleteRecipeWithPhoto(
                              ref.read(databaseProvider), recipe.id);
                          },
                          child: Card(
                            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                              leading: RecipeThumbnail(
                                imageUrl: recipe.imageUrl,
                                recipeTitle: recipe.title,
                                width: 56,
                                height: 56,
                                borderRadius: BorderRadius.circular(10),
                                fallbackColor: assignedCol != null
                                    ? parseCollectionColor(assignedCol.colorHex)
                                    : Colors.deepOrange,
                              ),
                              title: Text(recipe.title,
                                  style: const TextStyle(fontWeight: FontWeight.bold)),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(cleanPrepTime(recipe.prepTime) ?? unspecifiedTime),
                                  if (assignedCol != null) ...[
                                    const SizedBox(height: 4),
                                    Container(
                                      padding:
                                          const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: parseCollectionColor(assignedCol.colorHex)
                                            .withValues(alpha: 0.15),
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: parseCollectionColor(assignedCol.colorHex)
                                              .withValues(alpha: 0.5),
                                          width: 0.8,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Container(
                                            width: 8,
                                            height: 8,
                                            decoration: BoxDecoration(
                                              color: parseCollectionColor(assignedCol.colorHex),
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            assignedCol.name,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: parseCollectionColor(assignedCol.colorHex),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              trailing: PopupMenuButton<String>(
                                icon: const Icon(Icons.more_vert),
                                onSelected: (val) async {
                                  if (val == 'assign') {
                                    showAssignRecipeCollectionDialog(
                                      context,
                                      ref,
                                      recipeId: recipe.id,
                                      currentCollectionId: recipe.collectionId,
                                      collections: collections,
                                    );
                                  } else if (val == 'delete') {
                                    final confirmed = await showDialog<bool>(
                                      context: context,
                                      builder: (ctx) => AlertDialog(
                                        title: const Text('¿Eliminar receta?'),
                                        content:
                                            Text('Se borrará permanentemente "${recipe.title}".'),
                                        actions: [
                                          TextButton(
                                            onPressed: () => Navigator.pop(ctx, false),
                                            child: const Text('Cancelar'),
                                          ),
                                          FilledButton(
                                            style:
                                                FilledButton.styleFrom(backgroundColor: Colors.red),
                                            onPressed: () => Navigator.pop(ctx, true),
                                            child: const Text('Eliminar'),
                                          ),
                                        ],
                                      ),
                                    );
                                    if (confirmed == true) {
                                      RecipeImageService.deleteRecipeWithPhoto(
                              ref.read(databaseProvider), recipe.id);
                                    }
                                  }
                                },
                                itemBuilder: (ctx) => [
                                  const PopupMenuItem(
                                    value: 'assign',
                                    child: Row(
                                      children: [
                                        Icon(Icons.folder_outlined, size: 20),
                                        SizedBox(width: 8),
                                        Text('Asignar a caja'),
                                      ],
                                    ),
                                  ),
                                  const PopupMenuItem(
                                    value: 'delete',
                                    child: Row(
                                      children: [
                                        Icon(Icons.delete_outline, color: Colors.red, size: 20),
                                        SizedBox(width: 8),
                                        Text('Eliminar', style: TextStyle(color: Colors.red)),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => RecipeDetailScreen(recipe: recipe),
                                  ),
                                );
                              },
                            ),
                          ),
                        );
                      },
                      ),
                    );
                  },
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (err, _) => Center(child: Text('Error: $err')),
                ),
              ),
            ],
          ),
      floatingActionButton: CollapsibleFab(
        extended: _isFabExtended || _isProcessing,
        tooltip: 'Nueva receta',
        onPressed: _isProcessing ? null : _showSourceSelectionSheet,
        icon: _isProcessing
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
              )
            : const Icon(Icons.add),
        label: _isProcessing ? _statusMessage : 'Nueva receta',
      ),
      ),
    );
  }
}
