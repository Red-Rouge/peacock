import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:peacock/controller/count/count.dart';

class CountPage extends StatelessWidget {
  const CountPage({super.key});

  @override
  Widget build(BuildContext context) {
    final CountController controller = Get.find<CountController>();

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text('当前计数：'),
          Obx(
            () => Text(
              '${controller.count.value}',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
          ),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FloatingActionButton(
                heroTag: 'decrement',
                backgroundColor: Theme.of(context).colorScheme.secondary,
                onPressed: controller.decrement,
                tooltip: '减一',
                child: const Icon(Icons.remove),
              ),
              const SizedBox(width: 16),
              FloatingActionButton(
                heroTag: 'increment',
                onPressed: controller.increment,
                tooltip: '加一',
                child: const Icon(Icons.add),
              ),
            ],
          ),
          const SizedBox(height: 16),
          TextButton(onPressed: controller.reset, child: const Text('重置')),
        ],
      ),
    );
  }
}
