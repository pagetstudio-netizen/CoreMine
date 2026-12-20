import 'dart:async';
import 'package:flutter/material.dart';

class AdminTransactionSearch extends StatefulWidget {
  const AdminTransactionSearch({super.key, required this.onSearch});
  final ValueChanged<String> onSearch;

  @override
  State<AdminTransactionSearch> createState() => _AdminTransactionSearchState();
}

class _AdminTransactionSearchState extends State<AdminTransactionSearch> {
  final _controller = TextEditingController();
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: TextField(
          controller: _controller,
          onChanged: (value) {
            setState(() {});
            _timer?.cancel();
            _timer = Timer(const Duration(milliseconds: 350),
                () => widget.onSearch(value.trim()));
          },
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: 'Référence, ID, e-mail, téléphone ou compte',
            helperText: '250 dernières transactions correspondant à la recherche',
            suffixIcon: _controller.text.isEmpty ? null : IconButton(
              tooltip: 'Effacer la recherche',
              icon: const Icon(Icons.close),
              onPressed: () {
                _timer?.cancel();
                _controller.clear();
                setState(() {});
                widget.onSearch('');
              },
            ),
          ),
        ),
      );
}
