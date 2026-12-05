import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:kinetic_notes/models/enums.dart';
import 'package:kinetic_notes/models/folder.dart';
import 'package:kinetic_notes/providers/folder_provider.dart';
import 'package:kinetic_notes/services/auth_service.dart';
import 'package:kinetic_notes/theme/app_colors.dart';
import 'package:kinetic_notes/widgets/color_picker_widget.dart';

/// Screen / Sheet for creating or editing a folder with infinite nesting & security lock.
class FolderManagementScreen extends StatefulWidget {
  final Folder? existingFolder;
  final String? initialParentId;

  const FolderManagementScreen({
    super.key,
    this.existingFolder,
    this.initialParentId,
  });

  static Future<Folder?> show(
    BuildContext context, {
    Folder? existingFolder,
    String? initialParentId,
  }) {
    return Navigator.of(context).push<Folder>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (ctx) => FolderManagementScreen(
          existingFolder: existingFolder,
          initialParentId: initialParentId,
        ),
      ),
    );
  }

  @override
  State<FolderManagementScreen> createState() => _FolderManagementScreenState();
}

class _FolderManagementScreenState extends State<FolderManagementScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameController;
  late TextEditingController _pinController;
  late TextEditingController _smartTagController;

  late String? _selectedParentId;
  late int _selectedColor;
  late String _selectedIcon;
  late LockType _selectedLockType;
  late bool _isSmart;

  final List<String> _icons = [
    'folder',
    'folder_special',
    'church',
    'terminal',
    'work',
    'school',
    'code',
    'book',
    'lock',
    'star',
    'favorite',
    'label',
    'home',
    'business',
  ];

  @override
  void initState() {
    super.initState();
    final f = widget.existingFolder;
    _nameController = TextEditingController(text: f != null ? f.name : '');
    _pinController = TextEditingController();
    _smartTagController = TextEditingController(text: f?.smartTag ?? '');
    _selectedParentId = f?.parentId ?? widget.initialParentId;
    _selectedColor = f?.color ?? AppColors.palette.first.toARGB32();
    _selectedIcon = f?.icon ?? 'folder';
    _selectedLockType = f?.lockType ?? LockType.none;
    _isSmart = f?.isSmart ?? false;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _pinController.dispose();
    _smartTagController.dispose();
    super.dispose();
  }

  IconData _getIconData(String name) {
    return Folder.getIconData(name);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final folderProvider = context.read<FolderProvider>();
    final name = _nameController.text.trim();
    final smartTag = _isSmart ? _smartTagController.text.trim().replaceAll('#', '') : null;

    String? pinHash = widget.existingFolder?.pinHash;
    if (_selectedLockType == LockType.pin && _pinController.text.isNotEmpty) {
      pinHash = AuthService.instance.hashPin(_pinController.text.trim());
    }

    if (widget.existingFolder != null) {
      final updated = widget.existingFolder!.copyWith(
        name: name,
        parentId: () => _selectedParentId,
        color: _selectedColor,
        icon: _selectedIcon,
        isLocked: _selectedLockType != LockType.none,
        lockType: _selectedLockType,
        pinHash: () => pinHash,
        isSmart: _isSmart,
        smartTag: () => smartTag,
      );
      await folderProvider.updateFolder(updated);
      if (mounted) Navigator.of(context).pop(updated);
    } else {
      final created = await folderProvider.createFolder(
        name: name,
        parentId: _selectedParentId,
        color: _selectedColor,
        icon: _selectedIcon,
        lockType: _selectedLockType,
        lockPin: _selectedLockType == LockType.pin ? _pinController.text.trim() : null,
        isSmart: _isSmart,
        smartTag: smartTag,
      );
      if (mounted) Navigator.of(context).pop(created);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colorScheme = theme.colorScheme;
    final textColor = isDark ? const Color(0xFFF5F5F5) : const Color(0xFF1E1E1E);
    final hintColor = isDark ? const Color(0xFFA5A5A5) : const Color(0xFF757575);
    final folderProvider = context.watch<FolderProvider>();
    final allFolders = folderProvider.folders;

    // Filter out current folder and its descendants to prevent circular parent references
    final availableParents = allFolders.where((f) {
      if (widget.existingFolder == null) return true;
      return f.id != widget.existingFolder!.id && f.parentId != widget.existingFolder!.id;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existingFolder != null ? 'Edit Folder' : 'New Folder'),
        actions: [
          TextButton(
            onPressed: _save,
            child: const Text('Save', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            // Name Field
            TextFormField(
              controller: _nameController,
              autofocus: widget.existingFolder == null,
              style: TextStyle(
                color: textColor,
                fontSize: 16,
              ),
              decoration: InputDecoration(
                hintText: 'Enter folder name...',
                hintStyle: TextStyle(color: hintColor),
                prefixIcon: Icon(_getIconData(_selectedIcon), color: Color(_selectedColor)),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
              validator: (val) => val == null || val.trim().isEmpty ? 'Please enter a name' : null,
            ),
            const SizedBox(height: 24),

            // Parent Folder (Infinite Hierarchy)
            Text('Parent Folder', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                border: Border.all(color: colorScheme.outlineVariant),
                borderRadius: BorderRadius.circular(12),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String?>(
                  value: _selectedParentId,
                  isExpanded: true,
                  hint: const Text('Top-level (Root)'),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Row(
                        children: [
                          Icon(Icons.folder_outlined, color: Colors.grey),
                          SizedBox(width: 8),
                          Text('Top-level (Root)'),
                        ],
                      ),
                    ),
                    ...availableParents.map((f) => DropdownMenuItem<String?>(
                          value: f.id,
                          child: Row(
                            children: [
                              Icon(_getIconData(f.icon), color: Color(f.color)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  folderProvider.getFolderPath(f.id),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        )),
                  ],
                  onChanged: (val) => setState(() => _selectedParentId = val),
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Color Picker
            Text('Folder Color', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            ColorPickerWidget(
              selectedColor: _selectedColor,
              onColorSelected: (c) => setState(() => _selectedColor = c),
            ),
            const SizedBox(height: 24),

            // Icon Picker
            Text('Folder Icon', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: _icons.map((ic) {
                final isSelected = _selectedIcon == ic;
                return GestureDetector(
                  onTap: () => setState(() => _selectedIcon = ic),
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: isSelected ? colorScheme.primaryContainer : colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isSelected ? colorScheme.primary : Colors.transparent,
                        width: 2,
                      ),
                    ),
                    child: Icon(
                      _getIconData(ic),
                      color: isSelected ? colorScheme.primary : colorScheme.onSurfaceVariant,
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 28),

            // iPhone-Style Smart Folder
            Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: colorScheme.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.auto_awesome, color: colorScheme.primary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Smart Folder (iOS Style)',
                                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                              ),
                              Text(
                                'Automatically gathers notes matching a specific hashtag',
                                style: theme.textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: _isSmart,
                          onChanged: (val) => setState(() => _isSmart = val),
                        ),
                      ],
                    ),
                    if (_isSmart) ...[
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _smartTagController,
                        style: TextStyle(
                          color: textColor,
                          fontSize: 15,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Filter by Hashtag',
                          labelStyle: TextStyle(color: textColor),
                          hintText: 'e.g. scripture or dev',
                          hintStyle: TextStyle(color: hintColor),
                          prefixText: '#',
                          prefixIcon: const Icon(Icons.tag),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          helperText: 'Any note with this tag (e.g. #scripture) will automatically appear here.',
                          helperStyle: TextStyle(color: hintColor),
                        ),
                        validator: (val) {
                          if (_isSmart && (val == null || val.trim().isEmpty)) {
                            return 'Please enter a hashtag for this smart folder';
                          }
                          return null;
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Security Lock
            Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: colorScheme.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.security, color: colorScheme.primary),
                        const SizedBox(width: 8),
                        Text('Security Lock', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Locking a folder hides titles and protects all nested folders & notes until authenticated.',
                      style: theme.textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 12),
                    SegmentedButton<LockType>(
                      segments: const [
                        ButtonSegment(value: LockType.none, label: Text('None')),
                        ButtonSegment(value: LockType.pin, label: Text('PIN')),
                        ButtonSegment(value: LockType.biometric, label: Text('Biometric')),
                      ],
                      selected: {_selectedLockType},
                      onSelectionChanged: (set) => setState(() => _selectedLockType = set.first),
                    ),
                    if (_selectedLockType == LockType.pin) ...[
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _pinController,
                        obscureText: true,
                        keyboardType: TextInputType.number,
                        maxLength: 6,
                        style: TextStyle(
                          color: textColor,
                          fontSize: 16,
                        ),
                        decoration: InputDecoration(
                          labelText: widget.existingFolder?.pinHash != null ? 'Change 4-6 Digit PIN' : 'Set 4-6 Digit PIN',
                          labelStyle: TextStyle(color: textColor),
                          hintStyle: TextStyle(color: hintColor),
                          prefixIcon: const Icon(Icons.password),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        validator: (val) {
                          if (_selectedLockType == LockType.pin &&
                              widget.existingFolder?.pinHash == null &&
                              (val == null || val.length < 4)) {
                            return 'Enter at least 4 digits';
                          }
                          return null;
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
