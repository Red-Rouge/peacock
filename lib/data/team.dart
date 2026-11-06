import 'package:peacock/data/person.dart';

/// 团队/小队图标（资源路径与 ll_controller_2 保持一致）
const Map<Type, String> teamIconUrlMap = {
  MuseTeam: 'assets/icons/μ-s.webp', //μ's
  AqoursTeam: 'assets/icons/Aqours.webp', //Aqours
  NijigasakiTeam: 'assets/icons/Nijigasaki-High-School-zh-hant.webp', //虹ヶ咲
  LiellaTeam: 'assets/icons/Liella.webp', //Liella
  HasunosoraTeam:
      'assets/icons/Hasunosora-Girls-High-School-Idol-Club.webp', //蓮ノ空
  BluebirdTeam: 'assets/icons/IKIZULIVE.webp', //蓝鸟
  GmsTeam: 'assets/icons/2f69f961318dbabbebed92c5bb720226.webp', //学园偶像大师
};

const Map<SubTeam, String> subTeamIconUrlMap = {
  SubTeam.printemps: 'assets/icons/Printemps.webp',
  SubTeam.lilyWhite: 'assets/icons/Lily-White.webp',
  SubTeam.bibi: 'assets/icons/BiBi.webp',
  SubTeam.cyaRon: 'assets/icons/CYaRon.webp',
  SubTeam.azalea: 'assets/icons/AZALEA.webp',
  SubTeam.guiltyKiss: 'assets/icons/Guilty-Kiss.webp',
  SubTeam.azuna: 'assets/icons/A-Zu-Na.webp',
  SubTeam.qu4rtz: 'assets/icons/QU4RTZ.webp',
  SubTeam.diverdiva: 'assets/icons/DiverDiva.webp',
  SubTeam.r3birth: 'assets/icons/R3BIRTH.webp',
  SubTeam.catchu: 'assets/icons/CatChu.webp',
  SubTeam.kaleidosCore: 'assets/icons/KALEIDOSCORE.webp',
  SubTeam.syncri5e: 'assets/icons/5yncri5e.webp',
  SubTeam.ceriseBouquet: 'assets/icons/Cerise-Bouquet.webp',
  SubTeam.dollchestra: 'assets/icons/DOLLCHESTRA.webp',
  SubTeam.miraCraPark: 'assets/icons/Mira-Cra-Park.webp',
  SubTeam.edelNote: 'assets/icons/edelNote.webp',
  SubTeam.none: '',
};

/// 小队（母队下的分组）
class SubTeamGroup {
  const SubTeamGroup(
    this.members, {
    required this.url,
    required this.teamName,
  });

  final List<Member> members;
  final String url;
  final String teamName;

  Member index(int idx) {
    assert(
      idx >= 0 && idx < members.length,
      '索引[$idx]越界，小队共${members.length}人',
    );
    return members[idx];
  }

  List<Member> get allMembers => members;

  int get memberCount => members.length;
}

/// 团队基类
class BaseTeam {
  const BaseTeam(this._allMembers, {required this.url, required this.teamName});

  final List<Member> _allMembers;
  final String teamName;
  final String url;

  Member getIndex(int idx) {
    assert(
      idx >= 0 && idx < _allMembers.length,
      '索引[$idx]越界，队伍共${_allMembers.length}人',
    );
    return _allMembers[idx];
  }

  List<Member> get allMembers => _allMembers;

  List<SubTeamGroup> get subTeams => const <SubTeamGroup>[];

  int get memberCount => _allMembers.length;

  /// 按名字找成员（找不到返回 null）
  Member? findByName(String name) {
    for (final m in _allMembers) {
      if (m.name == name) return m;
    }
    return null;
  }
}

class MuseTeam extends BaseTeam {
  MuseTeam(super.members)
      : super(url: teamIconUrlMap[MuseTeam]!, teamName: 'μ\'s');

  SubTeamGroup get printemps => SubTeamGroup(
        allMembers.where((e) => e.subTeam == SubTeam.printemps).toList(),
        url: subTeamIconUrlMap[SubTeam.printemps]!,
        teamName: 'Printemps',
      );
  SubTeamGroup get lilyWhite => SubTeamGroup(
        allMembers.where((e) => e.subTeam == SubTeam.lilyWhite).toList(),
        url: subTeamIconUrlMap[SubTeam.lilyWhite]!,
        teamName: 'Lily White',
      );
  SubTeamGroup get bibi => SubTeamGroup(
        allMembers.where((e) => e.subTeam == SubTeam.bibi).toList(),
        url: subTeamIconUrlMap[SubTeam.bibi]!,
        teamName: 'BiBi',
      );

  @override
  List<SubTeamGroup> get subTeams => [printemps, lilyWhite, bibi];
}

class AqoursTeam extends BaseTeam {
  AqoursTeam(super.members)
      : super(url: teamIconUrlMap[AqoursTeam]!, teamName: 'Aqours');

  SubTeamGroup get cyaRon => SubTeamGroup(
        allMembers.where((e) => e.subTeam == SubTeam.cyaRon).toList(),
        url: subTeamIconUrlMap[SubTeam.cyaRon]!,
        teamName: 'CyaRon',
      );
  SubTeamGroup get azalea => SubTeamGroup(
        allMembers.where((e) => e.subTeam == SubTeam.azalea).toList(),
        url: subTeamIconUrlMap[SubTeam.azalea]!,
        teamName: 'Azalea',
      );
  SubTeamGroup get guiltyKiss => SubTeamGroup(
        allMembers.where((e) => e.subTeam == SubTeam.guiltyKiss).toList(),
        url: subTeamIconUrlMap[SubTeam.guiltyKiss]!,
        teamName: 'Guilty Kiss',
      );

  @override
  List<SubTeamGroup> get subTeams => [cyaRon, azalea, guiltyKiss];
}

class NijigasakiTeam extends BaseTeam {
  NijigasakiTeam(super.members)
      : super(url: teamIconUrlMap[NijigasakiTeam]!, teamName: '虹ヶ咲');

  SubTeamGroup get azuna => SubTeamGroup(
        allMembers.where((e) => e.subTeam == SubTeam.azuna).toList(),
        url: subTeamIconUrlMap[SubTeam.azuna]!,
        teamName: 'Azuna',
      );
  SubTeamGroup get qu4rtz => SubTeamGroup(
        allMembers.where((e) => e.subTeam == SubTeam.qu4rtz).toList(),
        url: subTeamIconUrlMap[SubTeam.qu4rtz]!,
        teamName: 'Qu4rtz',
      );
  SubTeamGroup get diverdiva => SubTeamGroup(
        allMembers.where((e) => e.subTeam == SubTeam.diverdiva).toList(),
        url: subTeamIconUrlMap[SubTeam.diverdiva]!,
        teamName: 'DiverDiva',
      );
  SubTeamGroup get r3birth => SubTeamGroup(
        allMembers.where((e) => e.subTeam == SubTeam.r3birth).toList(),
        url: subTeamIconUrlMap[SubTeam.r3birth]!,
        teamName: 'R3birth',
      );

  @override
  List<SubTeamGroup> get subTeams => [azuna, qu4rtz, diverdiva, r3birth];
}

class LiellaTeam extends BaseTeam {
  LiellaTeam(super.members)
      : super(url: teamIconUrlMap[LiellaTeam]!, teamName: 'Liella');

  SubTeamGroup get catchu => SubTeamGroup(
        allMembers.where((e) => e.subTeam == SubTeam.catchu).toList(),
        url: subTeamIconUrlMap[SubTeam.catchu]!,
        teamName: 'CatChu',
      );
  SubTeamGroup get kaleidosCore => SubTeamGroup(
        allMembers.where((e) => e.subTeam == SubTeam.kaleidosCore).toList(),
        url: subTeamIconUrlMap[SubTeam.kaleidosCore]!,
        teamName: 'Kaleidos Core',
      );
  SubTeamGroup get syncri5e => SubTeamGroup(
        allMembers.where((e) => e.subTeam == SubTeam.syncri5e).toList(),
        url: subTeamIconUrlMap[SubTeam.syncri5e]!,
        teamName: '5yncri5e',
      );

  @override
  List<SubTeamGroup> get subTeams => [catchu, kaleidosCore, syncri5e];
}

class HasunosoraTeam extends BaseTeam {
  HasunosoraTeam(super.members)
      : super(url: teamIconUrlMap[HasunosoraTeam]!, teamName: '蓮ノ空');

  SubTeamGroup get ceriseBouquet => SubTeamGroup(
        allMembers.where((e) => e.subTeam == SubTeam.ceriseBouquet).toList(),
        url: subTeamIconUrlMap[SubTeam.ceriseBouquet]!,
        teamName: 'Cerise Bouquet',
      );
  SubTeamGroup get dollchestra => SubTeamGroup(
        allMembers.where((e) => e.subTeam == SubTeam.dollchestra).toList(),
        url: subTeamIconUrlMap[SubTeam.dollchestra]!,
        teamName: 'Dollchestra',
      );
  SubTeamGroup get miraCraPark => SubTeamGroup(
        allMembers.where((e) => e.subTeam == SubTeam.miraCraPark).toList(),
        url: subTeamIconUrlMap[SubTeam.miraCraPark]!,
        teamName: 'Mira Cra Park',
      );
  SubTeamGroup get edelNote => SubTeamGroup(
        allMembers.where((e) => e.subTeam == SubTeam.edelNote).toList(),
        url: subTeamIconUrlMap[SubTeam.edelNote]!,
        teamName: 'Edel Note',
      );

  @override
  List<SubTeamGroup> get subTeams => [
        ceriseBouquet,
        dollchestra,
        miraCraPark,
        edelNote,
      ];
}

class BluebirdTeam extends BaseTeam {
  BluebirdTeam(super.members)
      : super(url: teamIconUrlMap[BluebirdTeam]!, teamName: 'Bluebird');
}

class GmsTeam extends BaseTeam {
  GmsTeam(super.members)
      : super(url: teamIconUrlMap[GmsTeam]!, teamName: 'Gms');
}
