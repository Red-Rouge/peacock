import 'package:flutter/material.dart';
import 'package:peacock/data/person.dart';
import 'package:peacock/data/team.dart';

export 'package:peacock/data/person.dart';
export 'package:peacock/data/team.dart';

class Team {
  static final muse = MuseTeam(const [
    Member(
      index: 0,
      name: '高坂穗乃果',
      color: Color(0xFFf38500),
      avatarUrl: 'assets/person/μ-s/4Kousaka-Honoka-m1dEvp.webp',
      styleUrl: 'assets/style/μ-s/4Honoka-Kosaka-enUIbY.webp',
      subTeam: SubTeam.printemps,
    ),
    Member(
      index: 1,
      name: '绚濑绘里',
      color: Color(0xFF7aeeff),
      avatarUrl: 'assets/person/μ-s/1Ayase-Eli-MqG2az.webp',
      styleUrl: 'assets/style/μ-s/1Eli-Ayase-0i22gZ.webp',
      subTeam: SubTeam.lilyWhite,
    ),
    Member(
      index: 2,
      name: '南小鸟',
      color: Color(0xFFcebfbf),
      avatarUrl: 'assets/person/μ-s/9Minami-Kotori-06DzDA.webp',
      styleUrl: 'assets/style/μ-s/9Kotori-Minami-pmeUfS.webp',
      subTeam: SubTeam.printemps,
    ),
    Member(
      index: 3,
      name: '园田海未',
      color: Color(0xFF1769ff),
      avatarUrl: 'assets/person/μ-s/13Sonoda-Umi-RVB62t.webp',
      styleUrl: 'assets/style/μ-s/13Umi-Sonoda-87PdWv.webp',
      subTeam: SubTeam.lilyWhite,
    ),
    Member(
      index: 4,
      name: '星空凛',
      color: Color(0xFFfff832),
      avatarUrl: 'assets/person/μ-s/2Hoshizora-Rin-sgemWZ.webp',
      styleUrl: 'assets/style/μ-s/2Rin-Hoshizora-YQwGdd.webp',
      subTeam: SubTeam.lilyWhite,
    ),
    Member(
      index: 5,
      name: '西木野真姬',
      color: Color(0xFFff503e),
      avatarUrl: 'assets/person/μ-s/10Nishikino-Maki-UFQB4E.webp',
      styleUrl: 'assets/style/μ-s/10Maki-Nishikino-K8bmgS.webp',
      subTeam: SubTeam.bibi,
    ),
    Member(
      index: 6,
      name: '东条希',
      color: Color(0xFFc455f6),
      avatarUrl: 'assets/person/μ-s/15Toujou-Nozomi-ToXNZh.webp',
      styleUrl: 'assets/style/μ-s/15Nozomi-Tojo-t1HIdk.webp',
      subTeam: SubTeam.bibi,
    ),
    Member(
      index: 7,
      name: '小泉花阳',
      color: Color(0xFF6ae673),
      avatarUrl: 'assets/person/μ-s/3Koizumi-Hanayo-kdVFUI.webp',
      styleUrl: 'assets/style/μ-s/3Hanayo-Koizumi-J8GVL9.webp',
      subTeam: SubTeam.printemps,
    ),
    Member(
      index: 8,
      name: '矢泽妮可',
      color: Color(0xFFff4f91),
      avatarUrl: 'assets/person/μ-s/18Yazawa-Nico-agidhY.webp',
      styleUrl: 'assets/style/μ-s/18Nico-Yazawa-6xRKFz.webp',
      subTeam: SubTeam.bibi,
    ),
  ]);

  static final aqours = AqoursTeam(const [
    Member(
      index: 0,
      name: '高海千歌',
      color: Color(0xffff9547),
      avatarUrl: 'assets/person/Aqours/14Takami-Chika-RUJSlZ.webp',
      styleUrl: 'assets/style/Aqours/14Chika-Takami-brKAgT.webp',
      subTeam: SubTeam.cyaRon,
    ),
    Member(
      index: 1,
      name: '樱内梨子',
      color: Color(0xffff9eac),
      avatarUrl: 'assets/person/Aqours/12Sakurauchi-Riko-xHBC2K.webp',
      styleUrl: 'assets/style/Aqours/12Riko-Sakurauchi-zi7HLA.webp',
      subTeam: SubTeam.azalea,
    ),
    Member(
      index: 2,
      name: '松浦果南',
      color: Color(0xff27c1b7),
      avatarUrl: 'assets/person/Aqours/8Matsuura-Kanan-qlLtYT.webp',
      styleUrl: 'assets/style/Aqours/8Kanan-Matsuura-ggaTyE.webp',
      subTeam: SubTeam.guiltyKiss,
    ),
    Member(
      index: 3,
      name: '黑泽黛雅',
      color: Color(0xffdb0839),
      avatarUrl: 'assets/person/Aqours/6Kurosawa-Dia-gjXWOR.webp',
      styleUrl: 'assets/style/Aqours/6Kurosawa-Dia-6lt4mR.webp',
      subTeam: SubTeam.guiltyKiss,
    ),
    Member(
      index: 4,
      name: '渡边曜',
      color: Color(0xff66c0ff),
      avatarUrl: 'assets/person/Aqours/17Watanabe-You-ohUDHk.webp',
      styleUrl: 'assets/style/Aqours/17You-Watanabe-7BkWzY.webp',
      subTeam: SubTeam.cyaRon,
    ),
    Member(
      index: 5,
      name: '津岛善子',
      color: Color(0xffc1cad4),
      avatarUrl: 'assets/person/Aqours/16Tsushima-Yoshiko-VytOHY.webp',
      styleUrl: 'assets/style/Aqours/16Yoshiko-Tsushima-es0BID.webp',
      subTeam: SubTeam.azalea,
    ),
    Member(
      index: 6,
      name: '国木田花丸',
      color: Color(0xffffd010),
      avatarUrl: 'assets/person/Aqours/5Kunikida-Hanamaru-nqbGF1.webp',
      styleUrl: 'assets/style/Aqours/5Hanamaru-Kunikida-p8yc7g.webp',
      subTeam: SubTeam.cyaRon,
    ),
    Member(
      index: 7,
      name: '小原鞠莉',
      color: Color(0xffc252c6),
      avatarUrl: 'assets/person/Aqours/11Ohara-Mari-npxzmE.webp',
      styleUrl: 'assets/style/Aqours/11Mari-Ohara-UoRF1G.webp',
      subTeam: SubTeam.guiltyKiss,
    ),
    Member(
      index: 8,
      name: '黑泽露比',
      color: Color(0xffff6fbe),
      avatarUrl: 'assets/person/Aqours/7Kurosawa-Ruby-UbPDc8.webp',
      styleUrl: 'assets/style/Aqours/7Ruby-Kurosawa-Ksr6sK.webp',
      subTeam: SubTeam.azalea,
    ),
  ]);

  // 虹咲学园学园偶像同好会
  static final nijigasaki = NijigasakiTeam(const [
    Member(
      index: 0,
      name: '上原步梦',
      color: Color(0xffed7d95),
      avatarUrl:
          'assets/person/Nijigasaki-High-School-zh-hant/102Uehara-Ayumu-TgB2p1.webp',
      styleUrl:
          'assets/style/Nijigasaki-High-School-zh-hant/102Ayumu-Uehara-88C5TP.webp',
      subTeam: SubTeam.azuna,
    ),
    Member(
      index: 1,
      name: '中须霞',
      color: Color(0xffe7d600),
      avatarUrl:
          'assets/person/Nijigasaki-High-School-zh-hant/67Nakasu-Kasumi-M5ZCuB.webp',
      styleUrl:
          'assets/style/Nijigasaki-High-School-zh-hant/67Kasumi-Nakasu-9jV7Cw.webp',
      subTeam: SubTeam.qu4rtz,
    ),
    Member(
      index: 2,
      name: '樱坂雫',
      color: Color(0xff01b7ed),
      avatarUrl:
          'assets/person/Nijigasaki-High-School-zh-hant/70Osaka-Shizuku-4TmRNm.webp',
      styleUrl:
          'assets/style/Nijigasaki-High-School-zh-hant/70Shizuku-Osaka-fhONm7.webp',
      subTeam: SubTeam.azuna,
    ),
    Member(
      index: 3,
      name: '朝香果林',
      color: Color(0xff485ec6),
      avatarUrl:
          'assets/person/Nijigasaki-High-School-zh-hant/24Asaka-Karin-fd7iBo.webp',
      styleUrl:
          'assets/style/Nijigasaki-High-School-zh-hant/24Karin-Asaka-KIOxzt.webp',
      subTeam: SubTeam.diverdiva,
    ),
    Member(
      index: 4,
      name: '宫下爱',
      color: Color(0xffff5800),
      avatarUrl:
          'assets/person/Nijigasaki-High-School-zh-hant/62Miyashita-Ai-3rwYaJ.webp',
      styleUrl:
          'assets/style/Nijigasaki-High-School-zh-hant/62Ai-Miyashita-ychbTF.webp',
      subTeam: SubTeam.diverdiva,
    ),
    Member(
      index: 5,
      name: '近江彼方',
      color: Color(0xffa664a0),
      avatarUrl:
          'assets/person/Nijigasaki-High-School-zh-hant/50Konoe-Kanata-xB16n7.webp',
      styleUrl:
          'assets/style/Nijigasaki-High-School-zh-hant/50Kanata-Konoe-wvHyyt.webp',
      subTeam: SubTeam.qu4rtz,
    ),
    Member(
      index: 6,
      name: '优木雪菜',
      color: Color(0xffd81c2f),
      avatarUrl:
          'assets/person/Nijigasaki-High-School-zh-hant/110Yuki-Setsuna-44Ojdt.webp',
      styleUrl:
          'assets/style/Nijigasaki-High-School-zh-hant/110Setsuna-Yuki-jaIEB5.webp',
      subTeam: SubTeam.azuna,
    ),
    Member(
      index: 7,
      name: '艾玛·维尔德',
      color: Color(0xff84c36e),
      avatarUrl:
          'assets/person/Nijigasaki-High-School-zh-hant/28Emma-Verde-cn5mja.webp',
      styleUrl:
          'assets/style/Nijigasaki-High-School-zh-hant/28Emma-Verde-QaBz2A.webp',
      subTeam: SubTeam.qu4rtz,
    ),
    Member(
      index: 8,
      name: '天王寺璃奈',
      color: Color(0xff9ca5b9),
      avatarUrl:
          'assets/person/Nijigasaki-High-School-zh-hant/97Tennoji-Rina-tZo8rZ.webp',
      styleUrl:
          'assets/style/Nijigasaki-High-School-zh-hant/97Tennoji-Rina-LP2faD.webp',
      subTeam: SubTeam.qu4rtz,
    ),
    Member(
      index: 9,
      name: '三船栞子',
      color: Color(0xff37b484),
      avatarUrl:
          'assets/person/Nijigasaki-High-School-zh-hant/113Mifune-Shioriko-o5YINu.webp',
      styleUrl:
          'assets/style/Nijigasaki-High-School-zh-hant/113Mifune-Shioriko-KoT3ZM.webp',
      subTeam: SubTeam.r3birth,
    ),
    Member(
      index: 10,
      name: '米娅·泰勒',
      color: Color(0xffa9a898),
      avatarUrl:
          'assets/person/Nijigasaki-High-School-zh-hant/123Mia-Taylor-88B8V6.webp',
      styleUrl:
          'assets/style/Nijigasaki-High-School-zh-hant/123Mia-Taylor-ckQ31W.webp',
      subTeam: SubTeam.r3birth,
    ),
    Member(
      index: 11,
      name: '钟岚珠',
      color: Color(0xfff8c8c4),
      avatarUrl:
          'assets/person/Nijigasaki-High-School-zh-hant/124Lanzhu-ttDPY2.webp',
      styleUrl:
          'assets/style/Nijigasaki-High-School-zh-hant/124Lanzhu-Zhong-iA2eSk.webp',
      subTeam: SubTeam.r3birth,
    ),
  ]);

  // Liella!
  static final liella = LiellaTeam(const [
    Member(
      index: 0,
      name: '涩谷香音',
      color: Color(0xffff7f27),
      avatarUrl: 'assets/person/Liella/118Shibuya-Kanon-v7t9EL.webp',
      styleUrl: 'assets/style/Liella/118Shibuya-Kanon-8gToxh.webp',
      subTeam: SubTeam.catchu,
    ),
    Member(
      index: 1,
      name: '唐可可',
      color: Color(0xffa0fff9),
      avatarUrl: 'assets/person/Liella/119Tang-Keke-DsQVZW.webp',
      styleUrl: 'assets/style/Liella/119Tang-Keke-Y0gr1U.webp',
      subTeam: SubTeam.kaleidosCore,
    ),
    Member(
      index: 2,
      name: '岚千砂都',
      color: Color(0xffff6e90),
      avatarUrl: 'assets/person/Liella/120Arashi-Chisato-NGhy5X.webp',
      styleUrl: 'assets/style/Liella/120Arashi-Chisato-f9rORV.webp',
      subTeam: SubTeam.syncri5e,
    ),
    Member(
      index: 3,
      name: '平安名堇',
      color: Color(0xff74f466),
      avatarUrl: 'assets/person/Liella/121Heanna-Sumire-pZiy0V.webp',
      styleUrl: 'assets/style/Liella/121Heanna-Sumire-xHHbfB.webp',
      subTeam: SubTeam.catchu,
    ),
    Member(
      index: 4,
      name: '叶月恋',
      color: Color(0xff0000a0),
      avatarUrl: 'assets/person/Liella/122Hazuki-Ren-vhPCUT.webp',
      styleUrl: 'assets/style/Liella/122Hazuki-Ren-sjRmgO.webp',
      subTeam: SubTeam.kaleidosCore,
    ),
    Member(
      index: 5,
      name: '樱小路希奈子',
      color: Color(0xfffff442),
      avatarUrl: 'assets/person/Liella/172Sakurakoji-Kinako-dQVwkG.webp',
      styleUrl: 'assets/style/Liella/172Sakurakoji-Kinako-JiWzs6.webp',
      subTeam: SubTeam.syncri5e,
    ),
    Member(
      index: 6,
      name: '米女芽衣',
      color: Color(0xffff3535),
      avatarUrl: 'assets/person/Liella/173Yoneme-Mei-tsct9m.webp',
      styleUrl: 'assets/style/Liella/173Yoneme-Mei-VrKiJF.webp',
      subTeam: SubTeam.catchu,
    ),
    Member(
      index: 7,
      name: '若叶四季',
      color: Color(0xffb2ffdd),
      avatarUrl: 'assets/person/Liella/174Wakana-Shiki-fxvbKO.webp',
      styleUrl: 'assets/style/Liella/174Wakana-Shiki-Brl88J.webp',
      subTeam: SubTeam.syncri5e,
    ),
    Member(
      index: 8,
      name: '鬼塚夏美',
      color: Color(0xffff51c4),
      avatarUrl: 'assets/person/Liella/175Onitsuka-Natsumi-pUUL81.webp',
      styleUrl: 'assets/style/Liella/175Onitsuka-Natsumi-7G3bW6.webp',
      subTeam: SubTeam.syncri5e,
    ),
    Member(
      index: 9,
      name: '维恩·玛格丽特',
      color: Color(0xffe49dfd),
      avatarUrl: 'assets/person/Liella/178Margarete-Wien-9s7aq5.webp',
      styleUrl: 'assets/style/Liella/178Margarete-Wien-69ss75.webp',
      subTeam: SubTeam.kaleidosCore,
    ),
    Member(
      index: 10,
      name: '鬼塚冬毬',
      color: Color(0xff4cd2e2),
      avatarUrl: 'assets/person/Liella/209Tomari-Onitsuka-oZzgZo.webp',
      styleUrl: 'assets/style/Liella/209Onitsuka-Tomari-9xS1G8.webp',
      subTeam: SubTeam.syncri5e,
    ),
  ]);

  // 莲ノ空女学院スクールアイドルクラブ
  static final hasunosora = HasunosoraTeam(const [
    Member(
      index: 0,
      name: '日野下花帆',
      color: Color(0xfff8b500),
      avatarUrl:
          'assets/person/Hasunosora-Girls-High-School-Idol-Club/203Kaho-Hinoshita-obf8Nh.webp',
      styleUrl:
          'assets/style/Hasunosora-Girls-High-School-Idol-Club/203Hinoshita-Kaho-M55tTq.webp',
      subTeam: SubTeam.ceriseBouquet,
    ),
    Member(
      index: 1,
      name: '村野沙耶香',
      color: Color(0xff5383c3),
      avatarUrl:
          'assets/person/Hasunosora-Girls-High-School-Idol-Club/204Sayaka-Murano-3nc2Ol.webp',
      styleUrl:
          'assets/style/Hasunosora-Girls-High-School-Idol-Club/204Murano-Sayaka-GKAmPd.webp',
      subTeam: SubTeam.dollchestra,
    ),
    Member(
      index: 2,
      name: '乙宗梢',
      color: Color(0xff68be8d),
      avatarUrl:
          'assets/person/Hasunosora-Girls-High-School-Idol-Club/205Kozue-Otomune-aCtlXr.webp',
      styleUrl:
          'assets/style/Hasunosora-Girls-High-School-Idol-Club/205Otomune-Kozue-yLEW79.webp',
      subTeam: SubTeam.ceriseBouquet,
    ),
    Member(
      index: 3,
      name: '夕雾缀理',
      color: Color(0xffba2636),
      avatarUrl:
          'assets/person/Hasunosora-Girls-High-School-Idol-Club/206Tsuzuri-Yugiri-jGUNrA.webp',
      styleUrl:
          'assets/style/Hasunosora-Girls-High-School-Idol-Club/206Yugiri-Tsuzuri-IRMSEx.webp',
      subTeam: SubTeam.dollchestra,
    ),
    Member(
      index: 4,
      name: '大泽瑠璃乃',
      color: Color(0xffe7609e),
      avatarUrl:
          'assets/person/Hasunosora-Girls-High-School-Idol-Club/207Rurino-Osawa-dh0WWJ.webp',
      styleUrl:
          'assets/style/Hasunosora-Girls-High-School-Idol-Club/207Osawa-Rurino-vxSA8c.webp',
      subTeam: SubTeam.miraCraPark,
    ),
    Member(
      index: 5,
      name: '藤岛慈',
      color: Color(0xffc8c2c6),
      avatarUrl:
          'assets/person/Hasunosora-Girls-High-School-Idol-Club/208Megumi-Fujishima-7wXwZW.webp',
      styleUrl:
          'assets/style/Hasunosora-Girls-High-School-Idol-Club/208Fujishima-Megumi-iK2YQu.webp',
      subTeam: SubTeam.miraCraPark,
    ),
    Member(
      index: 6,
      name: '百生吟子',
      color: Color(0xffa2d7dd),
      avatarUrl:
          'assets/person/Hasunosora-Girls-High-School-Idol-Club/224Ginko-Momose-0YjRmV.webp',
      styleUrl:
          'assets/style/Hasunosora-Girls-High-School-Idol-Club/224Momose-Ginko-FNDdrJ.webp',
      subTeam: SubTeam.ceriseBouquet,
    ),
    Member(
      index: 7,
      name: '徒町小铃',
      color: Color(0xfffad764),
      avatarUrl:
          'assets/person/Hasunosora-Girls-High-School-Idol-Club/225Kosuzu-Kachimachi-NQRyno.webp',
      styleUrl:
          'assets/style/Hasunosora-Girls-High-School-Idol-Club/225Kachimachi-Kosuzu-cumFkm.webp',
      subTeam: SubTeam.dollchestra,
    ),
    Member(
      index: 8,
      name: '安阳寺姬芽',
      color: Color(0xff9d8de2),
      avatarUrl:
          'assets/person/Hasunosora-Girls-High-School-Idol-Club/226Hime-Anyoji-r3RVtI.webp',
      styleUrl:
          'assets/style/Hasunosora-Girls-High-School-Idol-Club/226Anyoji-Hime-TivMaU.webp',
      subTeam: SubTeam.miraCraPark,
    ),
    Member(
      index: 9,
      name: '塞拉斯·柳田·利林费尔德',
      color: Color(0xfff56455),
      avatarUrl:
          'assets/person/Hasunosora-Girls-High-School-Idol-Club/230Ceras-Yanagida-Lilienfeld-PyBP4A.webp',
      styleUrl:
          'assets/style/Hasunosora-Girls-High-School-Idol-Club/230Ceras-Yanagida-Lilienfeld-Pj8ViY.webp',
      subTeam: SubTeam.edelNote,
    ),
    Member(
      index: 10,
      name: '桂城泉',
      color: Color(0xff1ebecd),
      avatarUrl:
          'assets/person/Hasunosora-Girls-High-School-Idol-Club/229Izumi-Katsuragi-8RhvDG.webp',
      styleUrl:
          'assets/style/Hasunosora-Girls-High-School-Idol-Club/229Izumi-Katsuragi-sbivmH.webp',
      subTeam: SubTeam.edelNote,
    ),
  ]);

  // blue bird
  static final bluebird = BluebirdTeam(const [
    Member(
      index: 0,
      name: '高桥波尔卡',
      color: Color(0xffffff66),
      avatarUrl: 'assets/person/blue bird/267Polka-Takahashi-of8qct.webp',
      styleUrl: 'assets/style/blue bird/267Polka-Takahashi-of8qct.webp',
      subTeam: SubTeam.none,
    ),
    Member(
      index: 1,
      name: '麻布麻衣',
      color: Color(0xff4d93d9),
      avatarUrl: 'assets/person/blue bird/268Mai-Azabu-NTVGA3.webp',
      styleUrl: 'assets/style/blue bird/268Mai-Azabu-NTVGA3.webp',
      subTeam: SubTeam.none,
    ),
    Member(
      index: 2,
      name: '五桐玲',
      color: Color(0xffb5e6a2),
      avatarUrl: 'assets/person/blue bird/269Akira-Goto-uOxz7f.webp',
      styleUrl: 'assets/style/blue bird/269Akira-Goto-uOxz7f.webp',
      subTeam: SubTeam.none,
    ),
    Member(
      index: 3,
      name: '駒形花火',
      color: Color(0xffff4747),
      avatarUrl: 'assets/person/blue bird/270Hanabi-Komagata-7u2gO0.webp',
      styleUrl: 'assets/style/blue bird/270Hanabi-Komagata-7u2gO0.webp',
      subTeam: SubTeam.none,
    ),
    Member(
      index: 4,
      name: '金澤奇跡',
      color: Color(0xffffb6c1),
      avatarUrl: 'assets/person/blue bird/271Miracle-Kanazawa-NFxAZ7.webp',
      styleUrl: 'assets/style/blue bird/271Miracle-Kanazawa-NFxAZ7.webp',
      subTeam: SubTeam.none,
    ),
    Member(
      index: 5,
      name: '调布乃理子',
      color: Color(0xffcc66ff),
      avatarUrl: 'assets/person/blue bird/272Noriko-Chofu-W2l36B.webp',
      styleUrl: 'assets/style/blue bird/272Noriko-Chofu-W2l36B.webp',
      subTeam: SubTeam.none,
    ),
    Member(
      index: 6,
      name: '春宮悠可里',
      color: Color(0xffc0e6f5),
      avatarUrl: 'assets/person/blue bird/273Yukuri-Harumiya-N5gp0a.webp',
      styleUrl: 'assets/style/blue bird/273Yukuri-Harumiya-N5gp0a.webp',
      subTeam: SubTeam.none,
    ),
    Member(
      index: 7,
      name: '此花輝夜',
      color: Color(0xffff5b9d),
      avatarUrl: 'assets/person/blue bird/274Aurora-Konohana-8eB7tm.webp',
      styleUrl: 'assets/style/blue bird/274Aurora-Konohana-8eB7tm.webp',
      subTeam: SubTeam.none,
    ),
    Member(
      index: 8,
      name: '花咲千鶴',
      color: Color(0xff3fbf7f),
      avatarUrl: 'assets/person/blue bird/275Midori-Yamada-8eUwC9.webp',
      styleUrl: 'assets/style/blue bird/275Midori-Yamada-8eUwC9.webp',
      subTeam: SubTeam.none,
    ),
    Member(
      index: 9,
      name: '佐佐木翔音',
      color: Color(0xfff2f2f2),
      avatarUrl: 'assets/person/blue bird/276Shion-Sasaki-EnFU5s.webp',
      styleUrl: 'assets/style/blue bird/276Shion-Sasaki-EnFU5s.webp',
      subTeam: SubTeam.none,
    ),
  ]);

  // blue bird
  static final gms = GmsTeam(const [
    Member(
      index: 0,
      name: '花海咲季',
      color: Color(0xFFea4a5b),
      avatarUrl: 'assets/person/Gakuen IDOLM@STER/280px-Saki_Hanami.webp',
      styleUrl:
          'assets/style/Gakuen IDOLM@STER/100px-Imas_gakuen_sign_hski.webp',
      subTeam: SubTeam.none,
    ),
    Member(
      index: 1,
      name: '月村手毬',
      color: Color(0xFF4FA0CE),
      avatarUrl: 'assets/person/Gakuen IDOLM@STER/280px-Temari_Tsukimura.webp',
      styleUrl:
          'assets/style/Gakuen IDOLM@STER/100px-Imas_gakuen_sign_ttmr.webp',
      subTeam: SubTeam.none,
    ),
    Member(
      index: 2,
      name: '藤田琴音',
      color: Color(0xFFFAD356),
      avatarUrl: 'assets/person/Gakuen IDOLM@STER/280px-Kotone_Fujita.webp',
      styleUrl:
          'assets/style/Gakuen IDOLM@STER/100px-Imas_gakuen_sign_fktn.webp',
      subTeam: SubTeam.none,
    ),
    Member(
      index: 3,
      name: '有村麻央',
      color: Color(0xFFA453A6),
      avatarUrl: 'assets/person/Gakuen IDOLM@STER/280px-Mao_Arimura.webp',
      styleUrl:
          'assets/style/Gakuen IDOLM@STER/100px-Imas_gakuen_sign_amao.webp',
      subTeam: SubTeam.none,
    ),
    Member(
      index: 4,
      name: '葛城莉莉娅',
      color: Color(0xFFEFFDFF),
      avatarUrl: 'assets/person/Gakuen IDOLM@STER/280px-Lilja_Katsuragi.webp',
      styleUrl:
          'assets/style/Gakuen IDOLM@STER/100px-Imas_gakuen_sign_kllj.webp',
      subTeam: SubTeam.none,
    ),
    Member(
      index: 5,
      name: '仓本千奈',
      color: Color(0xFFF8AC5E),
      avatarUrl: 'assets/person/Gakuen IDOLM@STER/280px-China_Kuramoto.webp',
      styleUrl:
          'assets/style/Gakuen IDOLM@STER/100px-Imas_gakuen_sign_kcna.webp',
      subTeam: SubTeam.none,
    ),
    Member(
      index: 6,
      name: '紫云清夏',
      color: Color(0xFFA2FD47),
      avatarUrl: 'assets/person/Gakuen IDOLM@STER/280px-Sumika_Shiun.webp',
      styleUrl: 'assets/transparent.webp',
      subTeam: SubTeam.none,
    ),
    Member(
      index: 7,
      name: '篠泽广',
      color: Color(0xFF48C6DA),
      avatarUrl: 'assets/person/Gakuen IDOLM@STER/280px-Shinosawa_Hiro.webp',
      styleUrl:
          'assets/style/Gakuen IDOLM@STER/100px-Imas_gakuen_sign_shro.webp',
      subTeam: SubTeam.none,
    ),
    Member(
      index: 8,
      name: '姬崎莉波',
      color: Color(0xFFF9C4D6),
      avatarUrl: 'assets/person/Gakuen IDOLM@STER/280px-Rinami_Himesaki.webp',
      styleUrl:
          'assets/style/Gakuen IDOLM@STER/100px-Imas_gakuen_sign_hrnm.webp',
      subTeam: SubTeam.none,
    ),
    Member(
      index: 9,
      name: '花海佑芽',
      color: Color(0xFFEF8472),
      avatarUrl: 'assets/person/Gakuen IDOLM@STER/280px-Ume_Hanami.webp',
      styleUrl:
          'assets/style/Gakuen IDOLM@STER/100px-Imas_gakuen_sign_hume.webp',
      subTeam: SubTeam.none,
    ),
    Member(
      index: 10,
      name: '十王星南',
      color: Color(0xFFF9C584),
      avatarUrl: 'assets/person/Gakuen IDOLM@STER/280px-Sena_Juo.webp',
      styleUrl:
          'assets/style/Gakuen IDOLM@STER/100px-Imas_gakuen_sign_jsna.webp',
      subTeam: SubTeam.none,
    ),
    Member(
      index: 11,
      name: '秦谷美铃',
      color: Color(0xFFA0B6DC),
      avatarUrl: 'assets/person/Gakuen IDOLM@STER/280px-Misuzu_Hataya.webp',
      styleUrl: 'assets/transparent.webp',
      subTeam: SubTeam.none,
    ),
    Member(
      index: 12,
      name: '雨夜燕',
      color: Color(0xFF7E64CF),
      avatarUrl: 'assets/person/Gakuen IDOLM@STER/280.webp',
      styleUrl: 'assets/transparent.webp',
      subTeam: SubTeam.none,
    ),
  ]);

  static final List<BaseTeam> allTeam = [
    muse,
    aqours,
    nijigasaki,
    liella,
    hasunosora,
    bluebird,
    gms,
  ];
  static BaseTeam getTeam(int index) {
    if (index < 0 || index >= allTeam.length) return muse;
    return allTeam[index];
  }

  static final int teamCount = allTeam.length;
}
