import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:flutter/material.dart';

/// Área rolável de uma aba da ficha, com puxar para atualizar.
class TabScroll extends StatelessWidget {
  final Future<void> Function() onRefresh;
  final List<Widget> children;
  final ScrollController? controller;
  const TabScroll(
      {super.key,
      required this.onRefresh,
      required this.children,
      this.controller});

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: AppColors.of(context).green,
      onRefresh: onRefresh,
      child: ListView(
        controller: controller,
        primary: false,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
            16, 16, 16, 24 + MediaQuery.paddingOf(context).bottom),
        children: children,
      ),
    );
  }
}
