import 'package:flutter/material.dart';

import '../state/editor_controller.dart';
import 'app_theme.dart';
import 'tool_actions.dart';
import 'tools.dart';

/// Bottom toolbar. Folders (Edit, Effects) open a second level with a back
/// arrow on the left, the same way CapCut does.
class EditorToolBar extends StatefulWidget {
  const EditorToolBar({super.key, required this.editor});

  final EditorController editor;

  @override
  State<EditorToolBar> createState() => _EditorToolBarState();
}

class _EditorToolBarState extends State<EditorToolBar> {
  final List<List<Tool>> _stack = [rootTools];

  List<Tool> get _level => _stack.last;

  void _tap(Tool tool) {
    if (tool.isFolder) {
      setState(() => _stack.add(tool.children));
    } else {
      ToolActions.run(context, widget.editor, tool);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 68,
      color: AppColors.panel,
      child: Row(
        children: [
          if (_stack.length > 1)
            InkWell(
              onTap: () => setState(_stack.removeLast),
              child: Container(
                width: 40,
                margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.panelHigh,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Icon(Icons.chevron_left),
              ),
            ),
          Expanded(
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: _level.length,
              itemBuilder: (_, i) => _ToolButton(tool: _level[i], onTap: () => _tap(_level[i])),
            ),
          ),
        ],
      ),
    );
  }
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({required this.tool, required this.onTap});

  final Tool tool;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dim = !tool.ready && !tool.isFolder;
    final color = dim ? AppColors.textDim : AppColors.text;
    return InkWell(
      onTap: onTap,
      child: SizedBox(
        width: 74,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(tool.icon, color: color, size: 24),
                const SizedBox(height: 4),
                Text(
                  tool.label,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: color, fontSize: 11, height: 1.1),
                ),
              ],
            ),
            if (tool.ai)
              const Positioned(
                top: 6,
                right: 14,
                child: Icon(Icons.auto_awesome, size: 11, color: AppColors.accent),
              ),
            if (tool.isNew)
              Positioned(
                top: 4,
                right: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2FBF9B),
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: const Text('New', style: TextStyle(fontSize: 8, color: Colors.white)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
