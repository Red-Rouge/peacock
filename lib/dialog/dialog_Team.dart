import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:peacock/controller/person/person_controller.dart';
import 'package:peacock/data/lovelive.dart';
import 'package:peacock/dialog/dialog_TeamCustom.dart';
import 'package:peacock/utils/floating_tip.dart';

class MemberTeamView extends StatelessWidget {
  const MemberTeamView({super.key});

  static List<Object> get sections {
    final list = <Object>[];
    for (final team in Team.allTeam) {
      list.add(team);
      list.addAll(team.subTeams);
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return DefaultTabController(
      length: 2,
      child: AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        titlePadding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
        contentPadding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        content: SizedBox(
          width: double.maxFinite,
          height: MediaQuery.of(context).size.height * 0.6,
          child: Column(
            children: [
              Stack(
                children: [
                  Positioned.fill(
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Row(
                        children: [
                          Expanded(
                            child: Container(
                              height: 3,
                              color: theme.colorScheme.primary.withValues(
                                alpha: 0.22,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Container(
                              height: 3,
                              color: theme.colorScheme.primary.withValues(
                                alpha: 0.22,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  TabBar(
                    indicatorColor: theme.colorScheme.primary,
                    indicatorSize: TabBarIndicatorSize.tab,
                    indicatorWeight: 3,
                    dividerColor: Colors.transparent,
                    tabs: const [
                      Tab(height: 16, child: SizedBox.shrink()),
                      Tab(height: 16, child: SizedBox.shrink()),
                    ],
                  ),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    const _TeamGrid(),
                    const Padding(
                      padding: EdgeInsets.only(top: 4),
                      child: CustomTeam(),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TeamGrid extends StatelessWidget {
  const _TeamGrid();

  Future<void> _apply(
    BuildContext context,
    List<Member> members,
    String name,
  ) async {
    final controller = Get.find<PersonController>();
    try {
      controller.clearMembers();
      final added = controller.addMembers(members);
      floatingTip('已载入「$name」$added 人', level: FloatingTipLevel.success);
    } on PersonException catch (e) {
      floatingTip(e.friendly, level: FloatingTipLevel.error);
      return;
    }
    if (context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final sections = MemberTeamView.sections;

    return GridView.builder(
      padding: const EdgeInsets.symmetric(vertical: 8),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 0.95,
      ),
      itemCount: sections.length,
      itemBuilder: (context, index) {
        final section = sections[index];
        final String iconPath;
        final List<Member> members;
        final String name;
        if (section is BaseTeam) {
          iconPath = section.url;
          members = section.allMembers;
          name = section.teamName;
        } else if (section is SubTeamGroup) {
          iconPath = section.url;
          members = section.allMembers;
          name = section.teamName;
        } else {
          return const SizedBox.shrink();
        }
        return _TeamCard(
          iconPath: iconPath,
          name: name,
          count: members.length,
          onTap: () => _apply(context, members, name),
        );
      },
    );
  }
}

class _TeamCard extends StatelessWidget {
  const _TeamCard({
    required this.iconPath,
    required this.name,
    required this.count,
    required this.onTap,
  });

  final String iconPath;
  final String name;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            children: [
              Expanded(
                child: Image.asset(
                  iconPath,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) =>
                      Icon(Icons.image, size: 32, color: theme.hintColor),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium,
              ),
              Text('$count 人', style: theme.textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}
