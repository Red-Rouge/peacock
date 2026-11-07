import 'package:get/get.dart';
import 'package:peacock/controller/person/person_controller.dart';
import 'package:peacock/data/lovelive.dart';

class MemberPickerController extends GetxController {
  PersonController get person => Get.find<PersonController>();

  final RxInt teamIndex = RxInt(0);

  List<BaseTeam> get teams => Team.allTeam;

  BaseTeam get team {
    final list = teams;
    if (list.isEmpty) {
      throw StateError('团队列表为空');
    }
    final index = teamIndex.value;
    final clamped = index < 0
        ? 0
        : (index >= list.length ? list.length - 1 : index);
    return list[clamped];
  }

  void pickTeam(int index) {
    if (index < 0 || index >= teams.length) return;
    if (index != teamIndex.value) teamIndex.value = index;
  }

  bool isSelected(Member member) => person.has(member);

  bool get isFull => person.isFull;

  int get memberCount => person.memberCount;

  int get maxMemberCount => PersonController.maxMemberCount;

  /// 选中就移除、未选中就加入；失败抛 [PersonException]，由界面决定怎么提示
  void toggle(Member member) {
    if (person.has(member)) {
      person.removeMember(member);
    } else {
      person.addMember(member);
    }
  }
}
