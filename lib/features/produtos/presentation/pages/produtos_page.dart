import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:barber_osbao/packages/design_system/theme/theme_colors.dart';
import 'package:barber_osbao/packages/design_system/theme/app_breakpoints.dart';
import 'package:barber_osbao/packages/design_system/layouts/app_page.dart';
import 'package:barber_osbao/packages/design_system/layouts/app_section.dart';
import 'package:barber_osbao/packages/design_system/organisms/app_table.dart';
import 'package:barber_osbao/packages/design_system/molecules/app_filters.dart';
import 'package:barber_osbao/packages/design_system/molecules/app_search_bar.dart';
import 'package:barber_osbao/packages/design_system/atoms/app_button.dart';
import 'package:barber_osbao/packages/design_system/atoms/app_status_chip.dart';
import 'package:barber_osbao/packages/design_system/molecules/app_input.dart';
import 'package:barber_osbao/packages/design_system/molecules/app_image_upload.dart';
import 'package:barber_osbao/packages/design_system/organisms/app_dialog.dart';
import 'package:barber_osbao/packages/core/shared/state/app_state.dart';
import 'package:barber_osbao/packages/core/utils/app_formatters.dart';
import 'package:barber_osbao/packages/core/utils/app_masks.dart';
import 'package:barber_osbao/features/produtos/domain/models/produto.dart';
import 'package:barber_osbao/features/produtos/presentation/controllers/produtos_controller.dart';
import 'package:barber_osbao/features/categorias/presentation/controllers/categorias_controller.dart';
import 'package:barber_osbao/packages/design_system/atoms/app_network_image.dart';

class ProdutosPage extends ConsumerStatefulWidget {
  const ProdutosPage({super.key});

  @override
  ConsumerState<ProdutosPage> createState() => _ProdutosPageState();
}

class _ProdutosPageState extends ConsumerState<ProdutosPage> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _selectedCategory = 'Todos';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(produtosControllerProvider);
    final categoriesState = ref.watch(categoriasControllerProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isMobile = AppBreakpoints.isMobile(context);

    // Resolve categories
    final List<String> categories = ['Todos'];
    if (categoriesState is AppSuccess<dynamic>) {
      final list = (categoriesState as AppSuccess).data;
      for (final cat in list) {
        if (cat.tipo == 'produtos') {
          categories.add(cat.nome);
        }
      }
    }
    // Fallback
    if (categories.length == 1) {
      categories.addAll([
        'Finalizadores',
        'Cuidados com a Barba',
        'Cabelo',
        'Consumíveis',
      ]);
    }

    return AppPage(
      title: 'Produtos',
      userName: 'Fábio Zvir',
      userAvatarUrl:
          'https://images.unsplash.com/photo-1534528741775-53994a69daeb?q=80&width=150',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Responsive toolbar
          if (isMobile) ...[
            AppSearchBar(
              controller: _searchController,
              placeholder: 'Pesquisar produto por nome, marca ou fornecedor...',
              onChanged: (val) =>
                  setState(() => _searchQuery = val.toLowerCase()),
              onClear: () => setState(() => _searchQuery = ''),
            ),
            const SizedBox(height: 10),
            AppButton(
              label: 'Novo Produto',
              icon: const Icon(Icons.add, size: 16),
              onPressed: () => _showFormDialog(
                context,
                categories.where((c) => c != 'Todos').toList(),
              ),
            ),
          ] else
            Row(
              children: [
                Expanded(
                  child: AppSearchBar(
                    controller: _searchController,
                    placeholder:
                        'Pesquisar produto por nome, marca ou fornecedor...',
                    onChanged: (val) =>
                        setState(() => _searchQuery = val.toLowerCase()),
                    onClear: () => setState(() => _searchQuery = ''),
                  ),
                ),
                const SizedBox(width: 16),
                AppButton(
                  label: 'Novo Produto',
                  icon: const Icon(Icons.add, size: 16),
                  onPressed: () => _showFormDialog(
                    context,
                    categories.where((c) => c != 'Todos').toList(),
                  ),
                ),
              ],
            ),
          const SizedBox(height: 16),
          AppFilters(
            options: categories,
            selectedOption: _selectedCategory,
            onSelected: (val) => setState(() => _selectedCategory = val),
          ),
          const SizedBox(height: 32),

          AppSection(
            title: 'Inventário de Produtos',
            subtitle:
                'Lista de produtos para revenda ou consumo interno com alertas de estoque crítico',
            child: _buildContent(
              state,
              isDark,
              categories.where((c) => c != 'Todos').toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContent(
    AppState<List<Produto>> state,
    bool isDark,
    List<String> formCategories,
  ) {
    if (state is AppLoading) {
      return const Padding(
        padding: EdgeInsets.all(40.0),
        child: Center(
          child: CircularProgressIndicator(color: ThemeColors.primary),
        ),
      );
    }

    if (state is AppError) {
      return Padding(
        padding: const EdgeInsets.all(40.0),
        child: Center(
          child: Text(
            'Erro: ${(state as AppError).message}',
            style: const TextStyle(color: ThemeColors.danger),
          ),
        ),
      );
    }

    final data = state.data ?? [];
    if (state is AppEmpty || data.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(40),
        alignment: Alignment.center,
        child: Text(
          'Nenhum produto cadastrado.',
          style: TextStyle(color: isDark ? Colors.white30 : Colors.grey),
        ),
      );
    }

    final filtered = data.where((p) {
      final matchesSearch =
          p.name.toLowerCase().contains(_searchQuery) ||
          p.brand.toLowerCase().contains(_searchQuery) ||
          p.supplier.toLowerCase().contains(_searchQuery) ||
          p.code.toLowerCase().contains(_searchQuery);

      final matchesCategory =
          _selectedCategory == 'Todos' || p.category == _selectedCategory;
      return matchesSearch && matchesCategory;
    }).toList();

    if (filtered.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(40),
        alignment: Alignment.center,
        child: Text(
          'Nenhum produto correspondente aos filtros.',
          style: TextStyle(color: isDark ? Colors.white30 : Colors.grey),
        ),
      );
    }

    return AppTable(
      minWidth: 900,
      columns: [
        AppTableColumn(label: 'IMAGEM', width: 60),
        AppTableColumn(label: 'PRODUTO', flex: 3),
        AppTableColumn(label: 'MÓDULO/CATEGORIA', flex: 2),
        AppTableColumn(label: 'FORNECEDOR', flex: 2),
        AppTableColumn(label: 'ESTOQUE', width: 90),
        AppTableColumn(label: 'V. VENDA', width: 110),
        AppTableColumn(label: 'STATUS', width: 90),
        AppTableColumn(label: 'AÇÕES', width: 130),
      ],
      rows: filtered.map((p) {
        final isLowStock = p.stock <= p.minStock;
        return AppTableRow(
          cells: [
            Builder(
              builder: (context) {
                final hasImage = p.imageUrl.trim().isNotEmpty;
                return InkWell(
                  onTap: hasImage
                      ? () => _showImageZoomDialog(context, p.imageUrl, p.name)
                      : null,
                  borderRadius: BorderRadius.circular(8),
                  child: Tooltip(
                    message: hasImage
                        ? 'Clique para ampliar imagem'
                        : 'Sem imagem cadastrada',
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: hasImage
                          ? AppNetworkImage(
                              url: p.imageUrl,
                              width: 44,
                              height: 44,
                              errorBuilder: (_) =>
                                  const Icon(Icons.broken_image_outlined, size: 24),
                            )
                          : Container(
                              width: 44,
                              height: 44,
                              color: isDark
                                  ? ThemeColors.darkBorder
                                  : Colors.grey.shade200,
                              child: Icon(
                                Icons.image_not_supported_outlined,
                                size: 20,
                                color: isDark ? Colors.white38 : Colors.black38,
                              ),
                            ),
                    ),
                  ),
                );
              },
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.name,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                Text(
                  'Cód: ${p.code} | Marca: ${p.brand}',
                  style: const TextStyle(fontSize: 10, color: Colors.grey),
                ),
              ],
            ),
            Text(p.category),
            Text(p.supplier),
            Row(
              children: [
                Text(
                  '${p.stock} un',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: isLowStock
                        ? ThemeColors.danger
                        : (isDark ? Colors.white : Colors.black87),
                  ),
                ),
                if (isLowStock) ...[
                  const SizedBox(width: 6),
                  Tooltip(
                    message:
                        'Estoque crítico: ${p.stock} un (Mínimo recomendado: ${p.minStock} un)',
                    child: const Icon(
                      Icons.warning_amber_rounded,
                      color: ThemeColors.danger,
                      size: 16,
                    ),
                  ),
                ],
              ],
            ),
            Text(
              AppFormatters.formatCurrency(p.price),
              style: const TextStyle(
                color: ThemeColors.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
            AppStatusChip(
              label: p.status ? 'Ativo' : 'Inativo',
              type: p.status ? AppStatusType.success : AppStatusType.danger,
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  icon: const Icon(
                    Icons.add_circle_outline,
                    size: 18,
                    color: ThemeColors.primary,
                  ),
                  onPressed: () =>
                      _showQuickMovementDialog(context, p, 'Entrada'),
                  tooltip: 'Entrada rápida',
                ),
                const SizedBox(width: 8),
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  icon: const Icon(
                    Icons.remove_circle_outline,
                    size: 18,
                    color: ThemeColors.warning,
                  ),
                  onPressed: () =>
                      _showQuickMovementDialog(context, p, 'Saída'),
                  tooltip: 'Saída rápida',
                ),
                const SizedBox(width: 8),
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  onPressed: () => _showFormDialog(context, formCategories, p),
                  tooltip: 'Editar',
                ),
                const SizedBox(width: 8),
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  icon: const Icon(
                    Icons.delete_outline,
                    size: 18,
                    color: ThemeColors.danger,
                  ),
                  onPressed: () => _showDeleteDialog(context, p),
                  tooltip: 'Excluir',
                ),
              ],
            ),
          ],
        );
      }).toList(),
    );
  }

  void _showImageZoomDialog(BuildContext context, String imageUrl, String name) {
    if (imageUrl.trim().isEmpty) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (ctx) => AppResponsiveDialog(
        title: name,
        subtitle: 'Visualização ampliada da imagem do produto',
        maxWidth: 580,
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: ThemeColors.primary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            ),
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text(
              'Fechar',
              style: TextStyle(
                color: Colors.black,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
        child: Container(
          decoration: BoxDecoration(
            color: isDark ? ThemeColors.darkSurface : Colors.grey.shade100,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isDark ? ThemeColors.darkBorder : Colors.grey.shade300,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: 280,
              maxHeight: 460,
            ),
            child: Center(
              child: InteractiveViewer(
                minScale: 1.0,
                maxScale: 4.0,
                // Sem largura: o zoom precisa da resolução original
                child: AppNetworkImage(
                  url: imageUrl,
                  fit: BoxFit.contain,
                  errorBuilder: (_) => Padding(
                    padding: const EdgeInsets.all(40),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.broken_image_outlined,
                          size: 48,
                          color: isDark ? Colors.white38 : Colors.grey,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Não foi possível carregar a imagem',
                          style: TextStyle(
                            color: isDark ? Colors.white54 : Colors.grey.shade600,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showFormDialog(
    BuildContext context,
    List<String> categories, [
    Produto? product,
  ]) {
    showDialog(
      context: context,
      builder: (ctx) =>
          _ProdutoFormDialog(categories: categories, product: product),
    );
  }

  void _showDeleteDialog(BuildContext context, Produto product) {
    AppConfirmDialog.show(
      context: context,
      title: 'Excluir Produto',
      message: 'Tem certeza que deseja excluir o produto "${product.name}"? Essa ação removerá o registro permanente no estoque.',
      confirmLabel: 'Excluir',
      confirmColor: ThemeColors.danger,
      confirmTextColor: Colors.white,
      icon: Icons.delete_outline,
      iconColor: ThemeColors.danger,
      details: [
        MapEntry('Produto', product.name),
        MapEntry('Código', product.code),
        MapEntry('Estoque Atual', '${product.stock} un'),
        MapEntry('Preço Venda', AppFormatters.formatCurrency(product.price)),
      ],
      onConfirm: () {
        ref
            .read(produtosControllerProvider.notifier)
            .removeProduto(product.id);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Produto "${product.name}" excluído.'),
            backgroundColor: ThemeColors.danger,
          ),
        );
      },
    );
  }

  void _showQuickMovementDialog(
    BuildContext context,
    Produto product,
    String type,
  ) {
    final qtyController = TextEditingController(text: '1');
    final reasonController = TextEditingController(text: '');
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (ctx) => AppResponsiveDialog(
        title: '$type de Estoque: ${product.name}',
        subtitle: 'Informe a quantidade e o motivo da movimentação',
        maxWidth: 480,
        actions: [
          TextButton(
            onPressed: () {
              qtyController.dispose();
              reasonController.dispose();
              Navigator.of(ctx).pop();
            },
            child: Text(
              'Cancelar',
              style: TextStyle(
                color: isDark ? Colors.white70 : Colors.black54,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: type == 'Entrada'
                  ? ThemeColors.success
                  : ThemeColors.warning,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: () {
              final qty = int.tryParse(qtyController.text.trim()) ?? 0;
              if (qty <= 0) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Informe uma quantidade maior que zero.'),
                    backgroundColor: ThemeColors.danger,
                  ),
                );
                return;
              }
              final reason = reasonController.text.trim();
              ref
                  .read(movimentacoesControllerProvider.notifier)
                  .addMovimentacao(
                    product.id,
                    product.name,
                    type,
                    qty,
                    reason.isEmpty
                        ? (type == 'Entrada'
                            ? 'Entrada rápida'
                            : 'Saída rápida')
                        : reason,
                  );
              qtyController.dispose();
              reasonController.dispose();
              Navigator.of(ctx).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    '$type de $qty un de "${product.name}" registrada com sucesso!',
                  ),
                  backgroundColor: type == 'Entrada'
                      ? ThemeColors.success
                      : Colors.orange.shade800,
                ),
              );
            },
            child: const Text(
              'Gravar Movimentação',
              style: TextStyle(
                color: Colors.black,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppInput(
              label: 'Quantidade',
              placeholder: 'Ex: 5',
              controller: qtyController,
              keyboardType: TextInputType.number,
              inputFormatters: [AppMasks.digitsOnly],
              validator: AppValidators.integer(required: true, min: 1),
            ),
            const SizedBox(height: 16),
            AppInput(
              label: 'Motivo / Justificativa',
              placeholder:
                  'Ex: Compra de lote, reposição, avaria, consumo...',
              controller: reasonController,
            ),
          ],
        ),
      ),
    );
  }
}

class _ProdutoFormDialog extends ConsumerStatefulWidget {
  final List<String> categories;
  final Produto? product;

  const _ProdutoFormDialog({required this.categories, this.product});

  @override
  ConsumerState<_ProdutoFormDialog> createState() => _ProdutoFormDialogState();
}

class _ProdutoFormDialogState extends ConsumerState<_ProdutoFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _brandController;
  late final TextEditingController _supplierController;
  late final TextEditingController _codeController;
  late final TextEditingController _costPriceController;
  late final TextEditingController _priceController;
  late final TextEditingController _stockController;
  late final TextEditingController _minStockController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _imageUrlController;

  late String _category;
  late bool _status;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    _nameController = TextEditingController(text: p?.name ?? '');
    _brandController = TextEditingController(text: p?.brand ?? '');
    _supplierController = TextEditingController(text: p?.supplier ?? '');
    _codeController = TextEditingController(text: p?.code ?? '');
    _costPriceController = TextEditingController(
      text: p != null ? AppMasks.formatCurrencyValue(p.costPrice) : '',
    );
    _priceController = TextEditingController(
      text: p != null ? AppMasks.formatCurrencyValue(p.price) : '',
    );
    _stockController = TextEditingController(text: p?.stock.toString() ?? '');
    _minStockController = TextEditingController(
      text: p?.minStock.toString() ?? '',
    );
    _descriptionController = TextEditingController(text: p?.description ?? '');
    _imageUrlController = TextEditingController(text: p?.imageUrl ?? '');
    _category =
        p?.category ??
        (widget.categories.isNotEmpty ? widget.categories[0] : 'Pomadas');
    _status = p?.status ?? true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _brandController.dispose();
    _supplierController.dispose();
    _codeController.dispose();
    _costPriceController.dispose();
    _priceController.dispose();
    _stockController.dispose();
    _minStockController.dispose();
    _descriptionController.dispose();
    _imageUrlController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final product = widget.product;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AppResponsiveDialog(
      title: product == null ? 'Cadastrar Produto' : 'Editar Produto',
      subtitle: product == null
          ? 'Cadastre novos itens para o estoque e controle de vendas'
          : 'Atualize os detalhes, custos e quantidades do produto',
      maxWidth: 660,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            'Cancelar',
            style: TextStyle(
              color: isDark ? Colors.white70 : Colors.black54,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 8),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: ThemeColors.primary,
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          onPressed: () {
            if (_formKey.currentState?.validate() ?? false) {
              final newProd = Produto(
                id: product?.id ?? '',
                name: _nameController.text.trim(),
                brand: _brandController.text.trim(),
                category: _category,
                supplier: _supplierController.text.trim(),
                code: _codeController.text.trim(),
                costPrice: AppMasks.parseCurrency(_costPriceController.text),
                price: AppMasks.parseCurrency(_priceController.text),
                stock: int.tryParse(_stockController.text.trim()) ?? 0,
                minStock: int.tryParse(_minStockController.text.trim()) ?? 0,
                description: _descriptionController.text.trim(),
                status: _status,
                imageUrl: _imageUrlController.text.trim(),
              );

              if (product == null) {
                ref
                    .read(produtosControllerProvider.notifier)
                    .addProduto(newProd);
              } else {
                ref
                    .read(produtosControllerProvider.notifier)
                    .editProduto(newProd);
              }
              Navigator.of(context).pop();
            }
          },
          child: const Text(
            'Salvar Produto',
            style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
          ),
        ),
      ],
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.03)
                    : Colors.grey.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isDark ? ThemeColors.darkBorder : Colors.grey.shade200,
                ),
              ),
              child: SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                title: Text(
                  'Produto Ativo',
                  style: TextStyle(
                    color: isDark ? Colors.white : Colors.black87,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  'Disponível para venda direta e inclusão em comandas',
                  style: TextStyle(
                    color: isDark ? Colors.white54 : Colors.black45,
                    fontSize: 12,
                  ),
                ),
                value: _status,
                activeThumbColor: ThemeColors.primary,
                onChanged: (val) => setState(() => _status = val),
              ),
            ),
            AppInput(
              label: 'Nome do Produto',
              placeholder: 'Ex: Pomada Modeladora Efeito Seco',
              controller: _nameController,
              validator: (val) =>
                  val == null || val.trim().isEmpty
                      ? 'Nome obrigatório'
                      : null,
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: AppInput(
                    label: 'Marca',
                    placeholder: 'Ex: BarberGroom',
                    controller: _brandController,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Categoria',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<String>(
                        dropdownColor: isDark
                            ? ThemeColors.darkSurface
                            : Colors.white,
                        initialValue: _category,
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: isDark
                              ? ThemeColors.darkSurface
                              : Colors.grey.shade50,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide(
                              color: isDark
                                  ? ThemeColors.darkBorder
                                  : Colors.grey.shade300,
                              width: 1.0,
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide(
                              color: isDark
                                  ? ThemeColors.darkBorder
                                  : Colors.grey.shade300,
                              width: 1.0,
                            ),
                          ),
                        ),
                        style: TextStyle(
                          color: isDark ? Colors.white : Colors.black87,
                          fontSize: 14,
                        ),
                        items: widget.categories
                            .map(
                              (c) => DropdownMenuItem(value: c, child: Text(c)),
                            )
                            .toList(),
                        onChanged: (val) {
                          if (val != null) setState(() => _category = val);
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: AppInput(
                    label: 'Fornecedor',
                    placeholder: 'Ex: Distribuidora XYZ',
                    controller: _supplierController,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: AppInput(
                    label: 'Código do Produto (SKU)',
                    placeholder: 'Ex: PROD-123',
                    controller: _codeController,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: AppInput(
                    label: 'Preço de Custo (R\$)',
                    placeholder: '0,00',
                    controller: _costPriceController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [AppMasks.currency],
                    validator: AppValidators.currency(required: true, min: 0.0),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: AppInput(
                    label: 'Preço de Venda (R\$)',
                    placeholder: '0,00',
                    controller: _priceController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [AppMasks.currency],
                    validator: AppValidators.currency(required: true, min: 0.01),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: AppInput(
                    label: 'Quantidade em Estoque',
                    placeholder: 'Ex: 24',
                    controller: _stockController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [AppMasks.digitsOnly],
                    validator: AppValidators.integer(required: true, min: 0),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: AppInput(
                    label: 'Estoque Mínimo (Alerta)',
                    placeholder: 'Ex: 5',
                    controller: _minStockController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [AppMasks.digitsOnly],
                    validator: AppValidators.integer(required: true, min: 0),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            AppImageUpload(
              label: 'Foto do Produto',
              controller: _imageUrlController,
              height: 180,
              helperText: 'Upload do arquivo ou informe o link',
            ),
            const SizedBox(height: 16),
            AppInput(
              label: 'Descrição',
              placeholder: 'Ex: Características do produto...',
              controller: _descriptionController,
              maxLines: 2,
            ),
          ],
        ),
      ),
    );
  }
}
