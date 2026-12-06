import Foundation

/// MDS 全量家具表（由 `Tools/room-assets/extract_furniture.py` 自动生成，勿手改）。
///
/// 数据来源：本机 `MDS.app` 的 Addressables 主包，逐件读取 prefab 的
/// MeshFilter → Mesh 顶点，沿 Transform 层级（含根节点 100 倍缩放）合成世界坐标，
/// 再取 AABB。已核实世界单位为**米**，`Cozy bed` = 1.30 × 0.99 × 1.81。
///
/// `surface` 由几何本身判定，不靠名字猜：
/// - `floor`：`minY ≈ 0`，XZ 居中，pivot 在地面；
/// - `wall`：`minX ≈ 0` 且朝 +X 伸展，pivot 在墙面；
/// - `ceiling`：`maxY ≈ 0` 且朝 -Y 下垂，pivot 在天花板。
///
/// 尺寸和造型都已经过**放置层归一化**：落地件底面贴 y=0、水平居中；
/// 挂墙件板面贴 z=0（朝 +z 往房间里长）、沿墙与上下居中；吊顶件顶面贴 y=0。
/// 所以这里读到的宽/深就是家具在房间里真正的横向/纵深尺寸，
/// 挂墙件的「深」是离墙凸出的厚度。
enum MDSFurnitureCatalog {
    /// 每行：`id|名称|族|挂载|宽cm|高cm|深cm|旗标`
    /// 旗标：1 可染色 · 2 可镜像 · 4 有碰撞
    static let tables: [String] = [
        // bed · 床 · 51 件
        """
        mds.baby.crib|婴儿床|bed|floor|105|70|65|7
        mds.bed.1.man.1|单人床 1|bed|floor|188|68|133|7
        mds.bed.1.man.2|单人床 2|bed|floor|189|82|116|7
        mds.bed.1.man.3|单人床 3|bed|floor|181|99|110|7
        mds.bed.for.2.people.1|双人床 1|bed|floor|200|55|163|7
        mds.bed.for.2.people.2|双人床 2|bed|floor|200|77|140|7
        mds.bed.for.2.people.3|双人床 3|bed|floor|187|65|144|7
        mds.bed.table|床上折叠小桌|bed|floor|52|20|29|7
        mds.bed.with.drapery|帷幔四柱床|bed|floor|182|176|168|7
        mds.bed.with.shelves|带书架收纳床|bed|floor|183|81|125|7
        mds.bed1|床 1|bed|floor|213|59|108|7
        mds.bed10|床 10|bed|floor|203|18|99|7
        mds.bed11|床 11|bed|floor|192|101|171|7
        mds.bed12|床 12|bed|floor|190|54|97|7
        mds.bed13|床 13|bed|floor|89|134|186|7
        mds.bed14|床 14|bed|floor|192|101|98|7
        mds.bed15|床 15|bed|floor|189|54|167|7
        mds.bed2|床 2|bed|floor|98|154|165|7
        mds.bed3|床 3|bed|floor|218|86|185|7
        mds.bed4|床 4|bed|floor|188|159|187|7
        mds.bed5|床 5|bed|floor|176|64|138|7
        mds.bed6|床 6|bed|floor|179|64|150|7
        mds.bed7|床 7|bed|floor|221|62|112|7
        mds.bed8|床 8|bed|floor|168|21|73|7
        mds.bed9|床 9|bed|floor|199|70|152|7
        mds.bedelevation|高架双层床|bed|floor|251|192|192|7
        mds.bedelevation2|高架双层床 2|bed|floor|188|161|162|7
        mds.bedside.cabinet.1|床头柜 1|bed|floor|34|37|32|7
        mds.bedside.cabinet.2|床头柜 2|bed|floor|43|53|39|7
        mds.bedside.cabinet.3|床头柜 3|bed|floor|43|45|36|7
        mds.bedside.cabinet.4|床头柜 4|bed|wall|53|21|25|7
        mds.bunk.bed|上下铺双层床|bed|floor|196|161|84|7
        mds.bunk.bed.1|上下铺双层床 1|bed|floor|184|146|174|7
        mds.bunk.bed.2|上下铺双层床 2|bed|floor|94|191|215|7
        mds.bunk.bed.3|上下铺双层床 3|bed|floor|125|167|216|7
        mds.bunk.bed.4.2|上下铺双层床 4 （2）|bed|floor|150|169|211|7
        mds.canopy.bed|四柱架子床|bed|floor|194|190|213|7
        mds.cozy.bed|温馨软包床|bed|floor|130|99|181|7
        mds.crib|婴儿摇篮床|bed|floor|80|93|140|7
        mds.duo.bed|豪华双人床|bed|floor|228|95|189|7
        mds.hanging.bed.2|悬吊摇床 （2）|bed|floor|94|65|187|7
        mds.loft.bed|工业风高架床|bed|floor|199|190|140|7
        mds.loft.bed.2|工业风高架床|bed|floor|110|159|145|7
        mds.loft.bed.minimal|极简高架床|bed|floor|162|182|182|7
        mds.loft.bed.with.couch|带沙发高架床|bed|floor|127|192|244|7
        mds.low.profile.bed|现代低矮地台床|bed|floor|194|64|231|7
        mds.messy.bed.1|慵懒凌乱床铺 1|bed|floor|179|85|205|7
        mds.messy.bed.2.2|慵懒凌乱床铺 2 2|bed|floor|186|76|199|7
        mds.messy.bed.3|慵懒凌乱床铺 3|bed|floor|120|81|195|7
        mds.solo.bed|现代单人床|bed|floor|211|94|106|7
        mds.solo.bed.2|现代单人床 2|bed|floor|207|82|109|7
        """,
        // seating · 座椅沙发 · 156 件
        """
        mds.bar.chair.1|吧台高脚椅 1|seating|floor|33|60|32|7
        mds.bar.chair.2|吧台高脚椅 2|seating|floor|33|79|37|7
        mds.barber.shop.chair|复古理发椅|seating|floor|69|113|78|7
        mds.barbershop.chair.2|复古理发椅 2|seating|floor|64|82|61|7
        mds.bean.bag.chair.new|新款懒人豆袋沙发|seating|floor|79|78|91|7
        mds.bean.bag.chair.new.2|新款懒人豆袋沙发 2|seating|floor|76|69|92|7
        mds.chair|休闲椅|seating|floor|61|80|98|7
        mds.chair.3|休闲椅 3|seating|floor|66|80|69|7
        mds.chair.4|休闲椅 4|seating|ceiling|74|177|50|7
        mds.chair.textured|肌理布艺休闲椅|seating|floor|77|67|53|7
        mds.chair1|休闲椅 1|seating|floor|67|110|111|7
        mds.chair10|休闲椅 10|seating|floor|80|84|101|7
        mds.chair11|休闲椅 11|seating|floor|89|99|100|7
        mds.chair12|休闲椅 12|seating|floor|81|92|76|7
        mds.chair13|休闲椅 13|seating|floor|107|64|118|7
        mds.chair14|休闲椅 14|seating|floor|106|61|126|7
        mds.chair15|休闲椅 15|seating|floor|99|87|120|7
        mds.chair16|休闲椅 16|seating|floor|86|94|91|7
        mds.chair17|休闲椅 17|seating|floor|82|79|96|7
        mds.chair18|休闲椅 18|seating|floor|110|65|110|7
        mds.chair19|休闲椅 19|seating|floor|106|83|115|7
        mds.chair2|休闲椅 2|seating|floor|107|74|110|7
        mds.chair2.1|休闲椅 2 1|seating|floor|29|59|29|7
        mds.chair20|休闲椅 20|seating|floor|95|77|103|7
        mds.chair21|休闲椅 21|seating|floor|65|96|69|7
        mds.chair22|休闲椅 22|seating|floor|76|93|61|7
        mds.chair23|休闲椅 23|seating|floor|70|81|68|7
        mds.chair24|休闲椅 24|seating|floor|173|86|64|7
        mds.chair25|休闲椅 25|seating|floor|55|87|62|7
        mds.chair26|休闲椅 26|seating|floor|81|82|67|7
        mds.chair27|休闲椅 27|seating|floor|72|120|63|7
        mds.chair28|休闲椅 28|seating|floor|54|81|69|7
        mds.chair29|休闲椅 29|seating|floor|70|94|66|7
        mds.chair3|休闲椅 3|seating|floor|83|69|77|7
        mds.chair30|休闲椅 30|seating|floor|67|78|72|7
        mds.chair31|休闲椅 31|seating|floor|63|72|56|7
        mds.chair32|休闲椅 32|seating|floor|67|117|65|7
        mds.chair33|休闲椅 33|seating|floor|64|95|60|7
        mds.chair34|休闲椅 34|seating|floor|70|113|60|7
        mds.chair35|休闲椅 35|seating|floor|70|113|60|7
        mds.chair36|休闲椅 36|seating|floor|67|107|65|7
        mds.chair37|休闲椅 37|seating|floor|72|129|64|7
        mds.chair38|休闲椅 38|seating|floor|70|109|60|7
        mds.chair39|休闲椅 39|seating|floor|73|120|65|7
        mds.chair4|休闲椅 4|seating|floor|100|79|92|7
        mds.chair40|休闲椅 40|seating|floor|67|111|65|7
        mds.chair41|休闲椅 41|seating|floor|73|120|65|7
        mds.chair42|休闲椅 42|seating|floor|84|76|88|7
        mds.chair43|休闲椅 43|seating|floor|48|39|48|7
        mds.chair44|休闲椅 44|seating|floor|33|37|33|7
        mds.chair45|休闲椅 45|seating|floor|36|41|97|7
        mds.chair46|休闲椅 46|seating|floor|94|35|88|7
        mds.chair47|休闲椅 47|seating|floor|41|41|41|7
        mds.chair48|休闲椅 48|seating|floor|34|31|35|7
        mds.chair49|休闲椅 49|seating|floor|29|31|57|7
        mds.chair5|休闲椅 5|seating|floor|103|56|103|7
        mds.chair50|休闲椅 50|seating|floor|105|38|105|7
        mds.chair51|休闲椅 51|seating|floor|43|39|83|7
        mds.chair52|休闲椅 52|seating|floor|44|37|44|7
        mds.chair55|休闲椅 55|seating|floor|77|39|67|7
        mds.chair56|休闲椅 56|seating|floor|45|30|45|7
        mds.chair57|休闲椅 57|seating|floor|53|34|53|7
        mds.chair58|休闲椅 58|seating|floor|56|28|59|7
        mds.chair59|休闲椅 59|seating|floor|75|130|78|7
        mds.chair6|休闲椅 6|seating|floor|88|91|83|7
        mds.chair60|休闲椅 60|seating|floor|74|126|78|7
        mds.chair61|休闲椅 61|seating|floor|81|118|78|7
        mds.chair62|休闲椅 62|seating|floor|49|102|56|7
        mds.chair63|休闲椅 63|seating|floor|80|93|68|7
        mds.chair64|休闲椅 64|seating|floor|63|84|70|7
        mds.chair65|休闲椅 65|seating|floor|78|71|89|7
        mds.chair66|休闲椅 66|seating|floor|87|76|101|7
        mds.chair67|休闲椅 67|seating|floor|62|126|75|7
        mds.chair68|休闲椅 68|seating|floor|66|127|74|7
        mds.chair69|休闲椅 69|seating|floor|43|85|48|7
        mds.chair7|休闲椅 7|seating|floor|109|103|101|7
        mds.chair70|休闲椅 70|seating|floor|59|118|62|7
        mds.chair71|休闲椅 71|seating|floor|50|73|56|7
        mds.chair72|休闲椅 72|seating|floor|37|71|43|7
        mds.chair73|休闲椅 73|seating|floor|61|122|75|7
        mds.chair74|休闲椅 74|seating|floor|69|118|77|7
        mds.chair8|休闲椅 8|seating|floor|87|69|86|7
        mds.chair9|休闲椅 9|seating|floor|88|96|96|7
        mds.cinema.chair|影院沙发椅|seating|floor|94|89|74|7
        mds.corner.sofa.1|转角组合沙发 1|seating|floor|209|57|137|7
        mds.corner.sofa.2|转角组合沙发 2|seating|floor|189|77|129|7
        mds.couch.textured|粗纺布艺长沙发|seating|floor|99|50|54|7
        mds.floor.sofa.with.coushions|带靠垫懒人地台沙发|seating|floor|111|52|108|7
        mds.fluffy.poufe.1|毛绒坐墩 1|seating|floor|76|31|76|7
        mds.garage.chair.on.wheel|修车滑轮矮凳|seating|floor|40|77|40|7
        mds.girl.chair|粉色少女电竞椅|seating|floor|69|127|77|7
        mds.h.chair|人体工学办公椅|seating|floor|73|106|71|7
        mds.hanging.chair|藤编吊篮椅|seating|floor|100|165|100|7
        mds.hanging.sofa|悬挂秋千沙发|seating|ceiling|214|66|68|7
        mds.home.cinema.chair|家庭影院真皮椅|seating|floor|86|80|83|7
        mds.kitchen.chair.1|餐桌椅 1|seating|floor|39|77|41|7
        mds.kitchen.chair.2|餐桌椅 2|seating|floor|46|78|43|7
        mds.leather.chair|真皮老板椅|seating|floor|72|108|71|7
        mds.leather.chair.1|真皮老板椅 1|seating|floor|58|72|56|7
        mds.leather.chair.2.2|真皮老板椅 2 （2）|seating|floor|53|36|54|7
        mds.loft.chair|工业风休闲椅|seating|floor|64|105|69|7
        mds.massage.chair|全身豪华按摩椅|seating|floor|67|102|118|7
        mds.mini.sofa|双人小沙发|seating|floor|149|59|100|7
        mds.petcouch1|宠物软垫沙发窝 1|seating|floor|43|13|38|7
        mds.petcouch2|宠物软垫沙发窝 2|seating|floor|62|16|62|7
        mds.petcouch3|宠物软垫沙发窝 3|seating|floor|43|28|51|7
        mds.plastic.chair|简约塑钢椅|seating|floor|64|90|65|7
        mds.pouffe|布艺坐墩|seating|floor|50|42|50|7
        mds.seat1|单人座墩 1|seating|floor|55|85|61|7
        mds.seat2|单人座墩 2|seating|floor|56|86|61|7
        mds.seat3|单人座墩 3|seating|floor|52|80|67|7
        mds.sofa|布艺沙发|seating|floor|161|80|90|7
        mds.sofa.1|布艺沙发 1|seating|floor|187|72|85|7
        mds.sofa.1.2|布艺沙发 1|seating|floor|199|94|132|7
        mds.sofa.2|布艺沙发 （2）|seating|floor|219|68|76|7
        mds.sofa.2.2|布艺沙发 2|seating|floor|204|56|88|7
        mds.sofa.2.3|布艺沙发 2|seating|floor|157|83|94|7
        mds.sofa.3|布艺沙发 3|seating|floor|258|78|99|7
        mds.sofa.4|布艺沙发 4|seating|floor|200|73|89|7
        mds.sofa.mini.2|迷你双人沙发 2|seating|floor|182|86|95|7
        mds.sofa1|布艺沙发 1|seating|floor|87|69|205|7
        mds.sofa10|布艺沙发 10|seating|floor|87|69|145|7
        mds.sofa11|布艺沙发 11|seating|floor|100|77|186|7
        mds.sofa12|布艺沙发 12|seating|floor|93|70|184|7
        mds.sofa13|布艺沙发 13|seating|floor|100|85|184|7
        mds.sofa14|布艺沙发 14|seating|floor|72|83|184|7
        mds.sofa15|布艺沙发 15|seating|floor|205|61|192|7
        mds.sofa16|布艺沙发 16|seating|floor|92|67|181|7
        mds.sofa17|布艺沙发 17|seating|floor|248|85|189|7
        mds.sofa18|布艺沙发 18|seating|floor|95|78|197|7
        mds.sofa19|布艺沙发 19|seating|floor|93|70|135|7
        mds.sofa2|布艺沙发 2|seating|floor|103|83|297|7
        mds.sofa20|布艺沙发 20|seating|floor|67|72|180|7
        mds.sofa21|布艺沙发 21|seating|floor|81|70|174|7
        mds.sofa22|布艺沙发 22|seating|floor|155|65|323|7
        mds.sofa23|布艺沙发 23|seating|floor|87|76|170|7
        mds.sofa24|布艺沙发 24|seating|floor|81|86|132|7
        mds.sofa25|布艺沙发 25|seating|floor|80|93|187|7
        mds.sofa26|布艺沙发 26|seating|floor|180|76|246|7
        mds.sofa27|布艺沙发 27|seating|floor|150|73|79|7
        mds.sofa28|布艺沙发 28|seating|floor|185|74|90|7
        mds.sofa29|布艺沙发 29|seating|floor|223|67|89|7
        mds.sofa3|布艺沙发 3|seating|floor|88|91|146|7
        mds.sofa30|布艺沙发 30|seating|floor|195|84|100|7
        mds.sofa4|布艺沙发 4|seating|floor|107|65|223|7
        mds.sofa5|布艺沙发 5|seating|floor|101|73|205|7
        mds.sofa6|布艺沙发 6|seating|floor|107|76|221|7
        mds.sofa7|布艺沙发 7|seating|floor|79|66|242|7
        mds.sofa8|布艺沙发 8|seating|floor|105|86|218|7
        mds.sofa9|布艺沙发 9|seating|floor|84|66|242|7
        mds.sofasfixed|组合模块大沙发|seating|floor|94|91|145|7
        mds.soft.chair|软包单人沙发椅|seating|floor|75|65|113|7
        mds.triangle.soft.chair|三角懒人沙发|seating|floor|69|77|102|7
        mds.vintage.sofa|复古真皮沙发|seating|floor|166|70|96|7
        mds.workbench|木工工作台|seating|floor|125|76|59|7
        mds.workbench.2|木工工作台 2|seating|floor|237|55|76|7
        """,
        // table · 桌台 · 116 件
        """
        mds.bowl.of.vegetables|蔬菜沙拉碗|table|floor|29|6|30|7
        mds.brick.table|砖砌风格茶几|table|floor|81|36|36|7
        mds.camping.table|露营折叠桌|table|floor|135|68|90|7
        mds.checkout.counter.1|超市收银台 1|table|floor|215|79|68|7
        mds.checkout.counter.2.2|超市收银台 2 （2）|table|floor|233|73|82|7
        mds.coffetable1|现代茶几 1|table|floor|121|22|121|7
        mds.coffetable10|现代茶几 10|table|floor|153|38|74|7
        mds.coffetable11|现代茶几 11|table|floor|157|27|68|7
        mds.coffetable12|现代茶几 12|table|floor|90|28|31|7
        mds.coffetable13|现代茶几 13|table|floor|91|30|91|7
        mds.coffetable14|现代茶几 14|table|floor|111|29|53|7
        mds.coffetable15|现代茶几 15|table|floor|55|46|55|7
        mds.coffetable16|现代茶几 16|table|floor|37|51|37|7
        mds.coffetable17|现代茶几 17|table|floor|63|44|63|7
        mds.coffetable18|现代茶几 18|table|floor|64|47|64|7
        mds.coffetable19|现代茶几 19|table|floor|110|26|110|7
        mds.coffetable2|现代茶几 2|table|floor|55|48|54|7
        mds.coffetable20|现代茶几 20|table|floor|99|24|115|7
        mds.coffetable21|现代茶几 21|table|floor|140|30|46|7
        mds.coffetable22|现代茶几 22|table|floor|76|27|101|7
        mds.coffetable23|现代茶几 23|table|floor|100|27|100|7
        mds.coffetable3|现代茶几 3|table|floor|102|30|109|7
        mds.coffetable4|现代茶几 4|table|floor|93|28|93|7
        mds.coffetable5|现代茶几 5|table|floor|132|39|62|7
        mds.coffetable6|现代茶几 6|table|floor|100|46|60|7
        mds.coffetable7|现代茶几 7|table|floor|117|26|86|7
        mds.coffetable8|现代茶几 8|table|floor|90|32|90|7
        mds.coffetable9|现代茶几 9|table|floor|120|42|51|7
        mds.crafting.desk|手工工作台|table|floor|100|50|68|7
        mds.crafting.desk.2|手工工作台 2|table|floor|111|76|53|7
        mds.desk1|书桌 1|table|floor|153|70|153|7
        mds.desk2|书桌 2|table|floor|142|68|57|7
        mds.desk3|书桌 3|table|floor|170|73|170|7
        mds.desk4|书桌 4|table|floor|124|23|124|7
        mds.deskmountfixed|桌面显示器悬臂架|table|ceiling|21|22|6|7
        mds.deskshelf|桌面增高置物架|table|floor|23|14|95|7
        mds.dnd.table|奇幻桌游长桌|table|floor|143|51|210|7
        mds.drawing.tablet.1|数位手绘屏 1|table|floor|38|2|21|7
        mds.drawing.tablet.2|数位手绘屏 2|table|floor|47|6|26|7
        mds.fold.out.table.with.storage|折叠收纳餐桌|table|wall|102|104|74|7
        mds.gaming.desk.with.shelf|带置物架电竞桌|table|floor|122|80|61|7
        mds.gaming.table|碳纤维电竞桌|table|floor|183|76|92|7
        mds.glass.table|钢化玻璃茶几|table|floor|38|48|38|7
        mds.kitchen.table.1|实木餐桌 1|table|floor|96|60|96|7
        mds.kitchen.table.2|实木餐桌 2|table|floor|114|58|65|7
        mds.kitchen.table.3|实木餐桌 3|table|floor|88|60|88|7
        mds.office.table.1|现代办公桌 1|table|floor|140|72|70|7
        mds.office.table.2|现代办公桌 2|table|floor|163|72|65|7
        mds.office.table.3|现代办公桌 3|table|floor|114|156|136|7
        mds.office.table.4|现代办公桌 4|table|floor|160|72|65|7
        mds.office.table.5|现代办公桌 5|table|floor|150|74|122|7
        mds.office.table.6|现代办公桌 6|table|floor|180|72|65|7
        mds.office.table.7|现代办公桌 7|table|floor|150|142|52|7
        mds.office.table.8|现代办公桌 8|table|floor|130|179|50|7
        mds.ping.pong.table|乒乓球台|table|floor|160|84|101|7
        mds.pool.table|美式台球桌|table|floor|174|74|220|7
        mds.portable.ssd|移动固态硬盘|table|floor|8|2|16|7
        mds.rising.desk|电动升降桌|table|floor|120|75|62|7
        mds.shelf.table|层板组合书桌|table|wall|201|10|48|7
        mds.shelftable2|层板边桌 2|table|wall|180|4|54|7
        mds.small.basket.to.place.on.table|桌面迷你收纳篮|table|floor|31|13|18|7
        mds.table|书桌|table|floor|137|75|66|7
        mds.table.1|书桌 1|table|floor|210|72|63|7
        mds.table.1.shelf|带书架一体书桌|table|floor|210|186|63|7
        mds.table.1.with.wood.texture|原木纹理书桌|table|floor|120|72|60|7
        mds.table.2|书桌 2|table|floor|214|72|63|7
        mds.table.2.with.wood.texture|胡桃木纹书桌|table|floor|120|12|45|7
        mds.table.3.with.wood.texture|橡木纹理书桌|table|floor|144|72|135|7
        mds.table.4.with.wood.texture|白蜡木纹书桌|table|floor|120|72|60|7
        mds.table.clock.1|桌面座钟 1|table|floor|19|9|4|7
        mds.table.clock.2|桌面座钟 2|table|floor|17|21|5|7
        mds.table.clock.3|桌面座钟 3|table|floor|48|16|8|7
        mds.table.on.wheels|带滑轮移动边桌|table|floor|49|72|47|7
        mds.table.organiser|桌面文具收纳盒|table|floor|15|21|12|7
        mds.table.organiser.1|桌面文具收纳盒 1|table|floor|28|3|22|7
        mds.table.organiser.2|桌面文具收纳盒 2|table|floor|22|19|8|7
        mds.table.organiser.3|桌面文具收纳盒 3|table|floor|19|25|15|7
        mds.table.shelf|桌面双层小书架|table|floor|34|58|17|7
        mds.table.with.cupboards|带双柜办公长桌|table|floor|171|74|63|7
        mds.table28|书桌 28|table|floor|140|154|82|7
        mds.table29|书桌 29|table|floor|120|155|48|7
        mds.table30|书桌 30|table|floor|166|72|77|7
        mds.table31|书桌 31|table|floor|144|73|63|7
        mds.tables1|组合茶几 1|table|floor|63|74|128|7
        mds.tables10|组合茶几 10|table|floor|84|72|218|7
        mds.tables11|组合茶几 11|table|floor|83|87|158|7
        mds.tables12|组合茶几 12|table|floor|61|75|150|7
        mds.tables13|组合茶几 13|table|floor|217|73|203|7
        mds.tables14|组合茶几 14|table|floor|63|70|140|7
        mds.tables15|组合茶几 15|table|floor|63|77|129|7
        mds.tables16|组合茶几 16|table|floor|69|93|193|7
        mds.tables17|组合茶几 17|table|floor|147|88|245|7
        mds.tables18|组合茶几 18|table|floor|69|58|140|7
        mds.tables19|组合茶几 19|table|floor|60|70|150|7
        mds.tables2|组合茶几 2|table|floor|64|101|150|7
        mds.tables20|组合茶几 20|table|floor|60|70|140|7
        mds.tables21|组合茶几 21|table|floor|60|70|200|7
        mds.tables22|组合茶几 22|table|floor|60|70|140|7
        mds.tables23|组合茶几 23|table|floor|60|70|140|7
        mds.tables24|组合茶几 24|table|floor|60|70|150|7
        mds.tables25|组合茶几 25|table|floor|160|69|156|7
        mds.tables26|组合茶几 26|table|floor|60|70|200|7
        mds.tables3|组合茶几 3|table|floor|66|73|158|7
        mds.tables4|组合茶几 4|table|floor|66|72|158|7
        mds.tables5|组合茶几 5|table|floor|72|76|206|7
        mds.tables6|组合茶几 6|table|floor|63|66|140|7
        mds.tables7|组合茶几 7|table|floor|186|184|167|7
        mds.tables8|组合茶几 8|table|floor|68|85|141|7
        mds.tables9|组合茶几 9|table|floor|66|73|158|7
        mds.tablet|平板电脑|table|floor|21|1|33|7
        mds.turntable|黑胶唱盘机|table|floor|38|12|30|7
        mds.vegetables.crate|木质蔬菜筐|table|floor|49|15|39|7
        mds.vegetables.crate.abbage|卷心菜木筐|table|floor|44|26|35|7
        mds.vegetables.crate.carrot|胡萝卜木筐|table|floor|44|13|35|7
        mds.vegetables.crate.cucumbers|黄瓜木筐|table|floor|44|13|35|7
        mds.vegetables.crate.pepper|彩椒木筐|table|floor|44|15|35|7
        """,
        // casework · 柜类 · 75 件
        """
        mds.artist.drawer|画师收纳抽屉柜|casework|floor|31|19|23|7
        mds.beige.corner.cabinet|米色转角橱柜|casework|floor|99|75|99|7
        mds.beige.default.cabinet.2|米色标准地柜 2|casework|floor|72|75|58|7
        mds.beige.default.cabinet.3|米色标准地柜 3|casework|floor|72|75|58|7
        mds.beige.tallcabinet|米色高立柜|casework|floor|60|178|54|7
        mds.beige.wall.cabinet.1|米色壁挂吊柜 1|casework|wall|68|85|27|7
        mds.beige.wall.cabinet.2.with.glass.2.3|米色玻璃门吊柜 2 （3）|casework|wall|68|85|26|7
        mds.beigewall.cabinet.3.2|米色壁挂吊柜 3 2|casework|wall|68|68|26|7
        mds.cabinet|储物柜|casework|floor|171|194|42|7
        mds.cash.drawer.1|收银钱箱 1|casework|floor|27|5|55|7
        mds.chest|复古储物箱|casework|floor|83|36|45|7
        mds.closet.1|衣橱 1|casework|floor|171|190|62|7
        mds.closet.2|衣橱 2|casework|floor|76|194|47|7
        mds.closet.2.2|衣橱 2|casework|floor|116|190|62|7
        mds.closet.3|衣橱 3|casework|floor|117|190|65|7
        mds.closet.3.2|衣橱 3|casework|floor|260|194|51|7
        mds.closet.4|衣橱 4|casework|floor|246|181|58|7
        mds.closet.4.2|衣橱 4|casework|floor|178|178|29|7
        mds.closet1|衣橱 1|casework|floor|132|194|46|7
        mds.cupboard|碗橱柜|casework|floor|69|152|28|7
        mds.cupboard.copy|餐边储物柜|casework|floor|91|63|1|7
        mds.cupboard1|碗橱柜 1|casework|floor|60|73|122|7
        mds.cupboard10|碗橱柜 10|casework|floor|38|70|110|7
        mds.cupboard11|碗橱柜 11|casework|floor|61|66|50|7
        mds.cupboard12|碗橱柜 12|casework|floor|52|66|104|7
        mds.cupboard13|碗橱柜 13|casework|floor|38|140|38|7
        mds.cupboard14|碗橱柜 14|casework|floor|42|196|78|7
        mds.cupboard15|碗橱柜 15|casework|floor|41|70|156|7
        mds.cupboard16|碗橱柜 16|casework|floor|44|68|170|7
        mds.cupboard17|碗橱柜 17|casework|floor|54|58|54|7
        mds.cupboard18|碗橱柜 18|casework|floor|61|66|91|7
        mds.cupboard19|碗橱柜 19|casework|floor|41|195|52|7
        mds.cupboard2|碗橱柜 2|casework|floor|23|117|132|7
        mds.cupboard20|碗橱柜 20|casework|floor|58|57|237|7
        mds.cupboard21|碗橱柜 21|casework|floor|33|175|104|7
        mds.cupboard22|碗橱柜 22|casework|floor|45|48|44|7
        mds.cupboard23|碗橱柜 23|casework|floor|48|78|80|7
        mds.cupboard24|碗橱柜 24|casework|floor|53|99|114|7
        mds.cupboard25|碗橱柜 25|casework|floor|48|78|133|7
        mds.cupboard26|碗橱柜 26|casework|floor|48|78|52|7
        mds.cupboard27|碗橱柜 27|casework|floor|76|184|38|7
        mds.cupboard28|碗橱柜 28|casework|floor|72|187|28|7
        mds.cupboard29|碗橱柜 29|casework|floor|110|62|40|7
        mds.cupboard3|碗橱柜 3|casework|floor|37|70|117|7
        mds.cupboard30|碗橱柜 30|casework|floor|85|184|42|7
        mds.cupboard31|碗橱柜 31|casework|floor|83|186|37|7
        mds.cupboard4|碗橱柜 4|casework|floor|33|195|50|7
        mds.cupboard5|碗橱柜 5|casework|floor|57|195|94|7
        mds.cupboard6|碗橱柜 6|casework|floor|30|122|72|7
        mds.cupboard7|碗橱柜 7|casework|floor|42|93|136|7
        mds.cupboard8|碗橱柜 8|casework|floor|64|102|119|7
        mds.cupboard9|碗橱柜 9|casework|floor|41|76|113|7
        mds.drawer.1|抽屉柜 1|casework|floor|120|80|40|7
        mds.drawer.2|抽屉柜 （2）|casework|floor|41|61|37|7
        mds.drawer.2.2|抽屉柜 2|casework|floor|103|66|40|7
        mds.drawer.3|抽屉柜 3|casework|floor|94|80|49|7
        mds.drawer.4|抽屉柜 4|casework|floor|41|160|41|7
        mds.drawer5|抽屉柜 5|casework|floor|90|36|43|7
        mds.drawer6|抽屉柜 6|casework|floor|73|46|27|7
        mds.glass.display.cabinet.2.1|双门玻璃展示柜 1|casework|floor|71|40|34|7
        mds.graffite.corner.cabinet|石墨灰转角橱柜|casework|floor|99|79|99|7
        mds.graffite.default.cabinet.2|石墨灰标准地柜 2|casework|floor|72|79|58|7
        mds.graffite.default.cabinet.3|石墨灰标准地柜 3|casework|floor|72|79|58|7
        mds.graffite.tall.cabinet|石墨灰高立柜|casework|floor|54|178|58|7
        mds.graffite.wall.cabinet.1|石墨灰壁挂吊柜 1|casework|wall|68|85|30|7
        mds.graffite.wall.cabinet.2.with.glass.2|石墨灰玻璃门吊柜 2|casework|wall|68|97|30|7
        mds.graffite.wall.cabinet.with.2.doors|石墨灰双门吊柜|casework|wall|68|85|30|7
        mds.l.cupboard|转角高柜|casework|floor|252|192|48|7
        mds.locker|金属更衣柜|casework|floor|119|135|40|7
        mds.loft.drawer|工业风抽屉柜|casework|floor|53|64|39|7
        mds.wall.cabinet|壁挂储物吊柜|casework|wall|31|120|16|7
        mds.wall.cabinet.1|壁挂储物吊柜 1|casework|wall|60|60|28|7
        mds.wall.cabinet.2|壁挂储物吊柜 2|casework|wall|69|22|25|7
        mds.wall.cupboard|壁挂碗碟柜|casework|wall|135|31|30|7
        mds.wardrobefixed|通顶大衣柜|casework|floor|35|170|124|7
        """,
        // shelving · 架类 · 85 件
        """
        mds.artist.pegboard|画具洞洞板|shelving|wall|50|69|5|7
        mds.backroom.storage.shelf|仓储货架|shelving|floor|66|140|27|7
        mds.bicycle.stand.on.wall|壁挂自行车架|shelving|wall|133|96|53|7
        mds.big.server.rack|大型服务器机柜|shelving|floor|57|160|43|7
        mds.blank.pegboard|空白洞洞板|shelving|wall|87|66|1|7
        mds.bread.shelf.2|面包陈列架 （2）|shelving|floor|83|169|77|7
        mds.candy.shelf|糖果陈列架|shelving|floor|58|95|34|7
        mds.car.stand|车模展示台|shelving|floor|162|171|269|7
        mds.circular.shelf|圆形壁挂博古架|shelving|wall|33|33|9|7
        mds.corner.product.stand|转角陈列展架|shelving|floor|141|184|141|7
        mds.corner.shelf|转角置物架|shelving|wall|46|27|35|7
        mds.cosmetic.display.stand|美妆展示架|shelving|floor|69|179|48|7
        mds.elliptical.track|椭圆健身机|shelving|floor|52|121|81|7
        mds.faucet.standing|立式水龙头|shelving|floor|6|32|18|7
        mds.folder.with.papers.standing|立式文件夹|shelving|floor|8|33|33|7
        mds.garage.shelf.1|车库重型货架 1|shelving|floor|39|64|64|7
        mds.garage.shelf.2|车库重型货架 2|shelving|floor|60|120|46|7
        mds.garage.shelf.3|车库重型货架 3|shelving|floor|151|70|46|7
        mds.garage.shelf.4|车库重型货架 4|shelving|floor|61|70|46|7
        mds.garage.shelf.5|车库重型货架 5|shelving|floor|75|187|34|7
        mds.garage.shelf.6|车库重型货架 6|shelving|wall|88|65|40|7
        mds.garage.shelf.7|车库重型货架 7|shelving|floor|75|77|34|7
        mds.grocery.shelf.single|单面超市货架|shelving|floor|57|176|28|7
        mds.guitar.on.stand.2|带琴架吉他 2|shelving|floor|28|80|21|7
        mds.guitar.stand|立式吉他架|shelving|floor|120|97|33|7
        mds.heart.shelf|心形壁挂置物架|shelving|floor|59|125|20|7
        mds.loft.shelf.1|工业风层架 1|shelving|wall|88|12|15|7
        mds.loyalty.card.stand|会员卡展示立牌|shelving|floor|20|10|12|7
        mds.magazine.stand|报刊杂志架|shelving|floor|60|163|53|7
        mds.magnetic.phone.stand.with.phone.fixed|磁吸手机支架|shelving|floor|10|23|12|7
        mds.metal.shelf|金属壁挂隔板|shelving|floor|90|121|35|7
        mds.mic.on.stand|立式麦克风|shelving|floor|43|48|6|7
        mds.pegboard|墙面洞洞板|shelving|wall|49|30|10|7
        mds.pegboard.display.wall.2|洞洞板展示墙 （2）|shelving|wall|60|100|10|7
        mds.phone.stand|桌面手机支架|shelving|floor|10|17|7|7
        mds.recordstand|黑胶唱片展示架|shelving|floor|78|83|42|7
        mds.server.rack|网络机柜|shelving|floor|15|11|22|7
        mds.shelf|置物架|shelving|wall|138|71|24|7
        mds.shelf.1|置物架 1|shelving|wall|69|52|12|7
        mds.shelf.2|置物架 2|shelving|floor|90|181|28|7
        mds.shelf.2.2|置物架 2 （2）|shelving|floor|24|93|24|7
        mds.shelf.3|置物架 3|shelving|wall|50|36|13|7
        mds.shelf.4|置物架 4|shelving|floor|97|143|35|7
        mds.shelf.5|置物架 5|shelving|wall|67|64|9|7
        mds.shelf1|置物架 1|shelving|floor|57|196|150|7
        mds.shelf10|置物架 10|shelving|floor|63|178|189|7
        mds.shelf11|置物架 11|shelving|floor|37|164|85|7
        mds.shelf12|置物架 12|shelving|wall|38|60|12|7
        mds.shelf13|置物架 13|shelving|floor|41|197|103|7
        mds.shelf14|置物架 14|shelving|floor|51|196|100|7
        mds.shelf15|置物架 15|shelving|floor|52|197|206|7
        mds.shelf16|置物架 16|shelving|floor|30|190|158|7
        mds.shelf17|置物架 17|shelving|floor|30|190|80|7
        mds.shelf18|置物架 18|shelving|floor|30|190|120|7
        mds.shelf19|置物架 19|shelving|floor|31|190|160|7
        mds.shelf2|置物架 2|shelving|wall|150|91|18|7
        mds.shelf20|置物架 20|shelving|floor|32|190|160|7
        mds.shelf3|置物架 3|shelving|floor|52|197|170|7
        mds.shelf4|置物架 4|shelving|wall|55|33|22|7
        mds.shelf5|置物架 5|shelving|floor|58|197|46|7
        mds.shelf6|置物架 6|shelving|floor|51|197|149|7
        mds.shelf7|置物架 7|shelving|floor|119|197|166|7
        mds.shelf8|置物架 8|shelving|floor|62|197|133|7
        mds.shelf9|置物架 9|shelving|floor|39|197|43|7
        mds.shelves.for.car.accessories|汽配零件货架|shelving|wall|52|104|25|7
        mds.shoes.stand.1|多层鞋架 1|shelving|floor|95|53|42|7
        mds.shoes.stand.2|多层鞋架 2|shelving|floor|88|54|49|7
        mds.snack.rack|零食陈列架|shelving|floor|62|76|37|7
        mds.standing.grinder|立式砂轮打磨机|shelving|floor|19|38|11|7
        mds.standing.hanger|落地衣帽架|shelving|floor|30|129|30|7
        mds.standing.picture.1|落地装饰画框 1|shelving|floor|25|29|19|7
        mds.standing.picture.2|落地装饰画框 2|shelving|floor|49|29|27|7
        mds.standing.shelf|落地多层博古架|shelving|floor|47|143|28|7
        mds.thread.shelf|彩色线轴架|shelving|wall|68|102|11|7
        mds.toytrack|玩具轨道套装|shelving|floor|96|4|60|7
        mds.triangular.shelf|三角转角层板|shelving|floor|58|76|55|7
        mds.tv.shelf.3|落地电视柜 3|shelving|floor|236|36|39|7
        mds.tv.shelf.4|落地电视柜 4|shelving|floor|210|38|44|7
        mds.vinyl.rack|黑胶唱片收纳架|shelving|floor|36|42|42|7
        mds.wall.product.shelves|壁挂商品陈列架|shelving|floor|147|184|30|7
        mds.wall.product.shelves.small|小号壁挂展示架|shelving|floor|147|107|30|7
        mds.wall.shelf.1|一字隔板壁架 1|shelving|wall|120|122|17|7
        mds.wall.shelf.2|一字隔板壁架 2|shelving|wall|50|74|13|7
        mds.wall.shelf.3|一字隔板壁架 3|shelving|wall|75|75|15|7
        mds.wall.shelf.4|一字隔板壁架 4|shelving|wall|80|80|20|7
        """,
        // screen · 屏幕 · 11 件
        """
        mds.double.screen|双联屏显示器|screen|wall|87|70|29|7
        mds.projector|高清投影仪|screen|floor|15|23|25|7
        mds.screen.door.1|纱窗推拉门 1|screen|floor|110|178|4|7
        mds.screen.door.2|纱窗推拉门 2|screen|floor|161|189|20|7
        mds.tv.1|液晶电视 1|screen|floor|148|91|14|7
        mds.tv.2|液晶电视 2|screen|floor|148|91|24|7
        mds.tv.remote|电视遥控器|screen|floor|4|1|15|7
        mds.tv.zone.1|背景墙电视组合柜 1|screen|floor|244|54|41|7
        mds.tv.zone.2|背景墙电视组合柜 2|screen|floor|236|148|50|7
        mds.tv1|液晶电视 1|screen|floor|18|67|103|7
        mds.tv2|液晶电视 2|screen|wall|194|116|2|7
        """,
        // computer · 电脑外设 · 155 件
        """
        mds.arc.monitor|环幕曲面显示器|computer|floor|78|67|28|7
        mds.bluetooth.headphones|头戴式蓝牙耳机|computer|floor|12|11|9|7
        mds.bluetooth.speaker|便携蓝牙音箱|computer|floor|20|8|8|7
        mds.box.from.cpu|处理器包装盒|computer|floor|14|14|7|7
        mds.box.from.gpu|显卡包装盒|computer|floor|44|22|12|7
        mds.capsule.pc.2|太空舱透明主机 （2）|computer|floor|54|43|42|7
        mds.cat.headphones|猫耳电竞耳机|computer|floor|17|7|20|7
        mds.central.speaker|中置声道音箱|computer|floor|39|11|23|7
        mds.closed.laptop|合盖笔记本电脑|computer|floor|30|2|20|7
        mds.decorative.big.gpu.on.wall.2|壁挂显卡展示件 2|computer|wall|60|26|9|7
        mds.double.gamepad.stand|双层手柄支架|computer|floor|24|35|17|7
        mds.double.gamepad.stand.2|双层手柄支架 2|computer|floor|27|24|16|7
        mds.dual.monitor.vertical.horizontal.mounted|横竖双联悬臂显示器|computer|floor|13|73|114|7
        mds.gamepad|游戏手柄|computer|floor|14|6|17|7
        mds.gamepad.on.stand|带底座游戏手柄|computer|floor|16|11|8|7
        mds.gaming.keyboard.1|背光电竞机械键盘 1|computer|floor|40|2|15|7
        mds.gaming.keyboard.2|背光电竞机械键盘 2|computer|floor|43|2|4|7
        mds.gaming.keyboard.3|背光电竞机械键盘 3|computer|floor|40|2|14|7
        mds.gaming.keyboard.3.add.part|电竞单手小键盘|computer|floor|40|1|12|7
        mds.gaming.keyboard.4|背光电竞机械键盘 4|computer|floor|37|2|15|7
        mds.gaming.mouse.1|轻量化电竞鼠标 1|computer|floor|7|3|12|7
        mds.gaming.mouse.2|轻量化电竞鼠标 2|computer|floor|6|4|12|7
        mds.gaming.mouse.3|轻量化电竞鼠标 3|computer|floor|6|4|13|7
        mds.gaming.mouse.4|轻量化电竞鼠标 4|computer|floor|8|4|13|7
        mds.gaming.pc.1|电竞水冷主机 1|computer|floor|32|54|60|7
        mds.gaming.pc.2|电竞水冷主机 2|computer|floor|16|50|62|7
        mds.gaming.pc.3|电竞水冷主机 3|computer|floor|23|58|68|7
        mds.gaming.pc.4|电竞水冷主机 4|computer|floor|20|31|55|7
        mds.gaming.pc.5|电竞水冷主机 5|computer|floor|24|53|63|7
        mds.gaming.router|多天线电竞路由器|computer|floor|27|18|15|7
        mds.gpu|独立显卡|computer|floor|36|4|15|7
        mds.headphones|头戴式耳机|computer|floor|18|8|17|7
        mds.headphones.on.stand|带支架头戴式耳机|computer|floor|6|22|22|7
        mds.headphones.to.wall|壁挂头戴式耳机|computer|wall|21|21|9|7
        mds.headphones.wooden.stand|实木耳机架|computer|floor|19|31|12|7
        mds.home.theater.speaker|家庭影院落地音箱|computer|floor|31|120|30|7
        mds.jbl.speakers|桌面低音炮音箱|computer|floor|22|48|22|7
        mds.keyboard.1.low.profile|矮轴超薄机械键盘|computer|floor|30|3|11|7
        mds.keyboard.2|机械键盘 2|computer|floor|39|2|14|7
        mds.keyboard.on.stand|展示架机械键盘|computer|floor|32|12|7|7
        mds.keyboard.round.keycaps|复古圆键帽键盘|computer|floor|45|3|14|7
        mds.keyboard1|机械键盘 1|computer|floor|13|2|41|7
        mds.keyboard10|机械键盘 10|computer|floor|6|7|11|7
        mds.keyboard11|机械键盘 11|computer|floor|6|1|6|7
        mds.keyboard2|机械键盘 2|computer|floor|9|1|29|7
        mds.keyboard3|机械键盘 3|computer|floor|12|1|33|7
        mds.keyboard4|机械键盘 4|computer|floor|11|1|29|7
        mds.keyboard5|机械键盘 5|computer|floor|13|1|41|7
        mds.keyboard6|机械键盘 6|computer|floor|13|1|34|7
        mds.keyboard7|机械键盘 7|computer|floor|11|1|29|7
        mds.keyboard8|机械键盘 8|computer|floor|9|1|8|7
        mds.keyboard9|机械键盘 9|computer|floor|9|1|29|7
        mds.klipsch.center.speaker|古铜振膜中置音箱|computer|floor|60|13|17|7
        mds.laptop|笔记本电脑|computer|floor|25|36|37|7
        mds.laptop.1|笔记本电脑 1|computer|floor|40|29|36|7
        mds.laptop.2|笔记本电脑 2|computer|floor|36|25|31|7
        mds.laptop.on.stand.wide.open|支架展开笔记本电脑|computer|floor|36|37|28|7
        mds.laptop.on.vertical.stand|立式收纳笔记本电脑|computer|floor|37|29|13|7
        mds.laptop.stand|笔记本散热支架|computer|floor|31|18|26|7
        mds.microphone.1|电容麦克风 1|computer|floor|10|25|11|7
        mds.microphone.2|电容麦克风 2|computer|floor|8|20|9|7
        mds.mixer.console.big|大型专业调音台|computer|floor|56|7|26|7
        mds.mixer.console.small|小型桌面调音台|computer|floor|35|9|34|7
        mds.monitor.laptop.stand|显示器与笔记本双臂架|computer|floor|93|51|37|7
        mds.monitor.on.mount.single|单臂悬停显示器|computer|floor|14|59|80|7
        mds.monitor.vertical.no.gap|竖屏无缝副屏显示器|computer|floor|13|73|41|7
        mds.monitor.wall.mounted.tilted|壁挂倾角显示器|computer|wall|74|41|15|7
        mds.monitor1|显示器 1|computer|floor|52|72|43|7
        mds.monitor10|显示器 10|computer|floor|18|55|61|7
        mds.monitor11|显示器 11|computer|floor|15|17|26|7
        mds.monitor2|显示器 2|computer|floor|67|56|18|7
        mds.monitor3|显示器 3|computer|floor|75|56|30|7
        mds.monitor4|显示器 4|computer|floor|19|49|76|7
        mds.monitor5|显示器 5|computer|wall|103|62|3|7
        mds.monitor6|显示器 6|computer|floor|29|86|61|7
        mds.monitor7|显示器 7|computer|floor|16|49|122|7
        mds.monitor8|显示器 8|computer|floor|31|86|112|7
        mds.monitor9|显示器 9|computer|floor|36|86|112|7
        mds.monitoronstand1|标准底座显示器 1|computer|floor|61|119|236|7
        mds.monitoronstand2|标准底座显示器 2|computer|floor|48|109|175|7
        mds.mouse|无线鼠标|computer|floor|6|4|12|7
        mds.mouse.01|无线鼠标 01|computer|floor|6|4|11|7
        mds.mouse.1|无线鼠标 1|computer|floor|9|4|14|7
        mds.mouse.2|无线鼠标 2|computer|floor|6|4|13|7
        mds.mouse.dock|鼠标无线充电底座|computer|floor|6|5|10|7
        mds.mouse.on.stand|固线器电竞鼠标|computer|floor|8|11|11|7
        mds.mouse.with.custom.image|彩绘定制鼠标|computer|floor|6|4|12|7
        mds.mouse1|无线鼠标 1|computer|floor|11|2|6|7
        mds.mouse2|无线鼠标 2|computer|floor|10|3|5|7
        mds.mouse3|无线鼠标 3|computer|floor|11|3|6|7
        mds.mouse4|无线鼠标 4|computer|floor|11|4|6|7
        mds.mousepad1|加厚鼠标垫 1|computer|floor|24|1|29|7
        mds.mousepad2|加厚鼠标垫 2|computer|floor|42|1|60|7
        mds.mousepad3|加厚鼠标垫 3|computer|floor|30|1|36|7
        mds.mousepad4|加厚鼠标垫 4|computer|floor|42|1|90|7
        mds.music.monitor.horizontal|卧式监听音箱|computer|floor|46|152|46|7
        mds.music.monitor.vertical|立式监听音箱|computer|floor|26|114|19|7
        mds.n34.curved.monitor|34寸带鱼曲面屏|computer|floor|20|48|90|7
        mds.n3d.printer|立体打印机|computer|floor|41|54|37|7
        mds.n3d.printer.2|立体打印机 2|computer|floor|31|44|29|7
        mds.n3d.printer.3|立体打印机 3|computer|floor|39|63|28|7
        mds.n60.keyboard|紧凑机械键盘|computer|floor|38|2|13|7
        mds.n75.keyboard|配列机械键盘|computer|floor|39|4|16|7
        mds.other.pc.boxes.1|电脑硬件包装盒组 1|computer|floor|36|36|8|7
        mds.other.pc.boxes.2|电脑硬件包装盒组 2|computer|floor|15|15|8|7
        mds.pc.case|透明侧透机箱|computer|floor|22|49|54|7
        mds.pc.case.1|透明侧透机箱 1|computer|floor|42|34|31|7
        mds.pc.case.1.2|透明侧透机箱 1 2|computer|floor|26|57|52|7
        mds.pc.case.2|透明侧透机箱 2|computer|floor|31|57|69|7
        mds.pc.case.2.2|透明侧透机箱 2 （2）|computer|floor|35|25|18|7
        mds.pc.case.3|透明侧透机箱 3|computer|floor|30|51|54|7
        mds.pc.case.3.2.2|透明侧透机箱 3 2 （2）|computer|floor|42|44|41|7
        mds.pc.case.4|透明侧透机箱 4|computer|floor|29|59|64|7
        mds.pc.case.4.3|透明侧透机箱 4 3|computer|floor|56|52|35|7
        mds.pc.case.5|透明侧透机箱 5|computer|floor|33|54|63|7
        mds.pc.case.6|透明侧透机箱 6|computer|floor|27|49|64|7
        mds.pc.case.7|透明侧透机箱 7|computer|floor|32|38|46|7
        mds.pc.case.8|透明侧透机箱 8|computer|floor|26|57|63|7
        mds.pc.case2|透明侧透机箱 2|computer|wall|65|53|8|7
        mds.pc.desk.1|电脑书桌 1|computer|floor|121|73|63|7
        mds.pc.desk2|电脑书桌 2|computer|floor|104|76|54|7
        mds.pc.monitor.1|高清电脑显示器 1|computer|wall|97|32|32|7
        mds.pc.monitor.2|高清电脑显示器 2|computer|floor|102|49|22|7
        mds.pc.place|主机托架|computer|floor|174|171|125|7
        mds.portable.console|便携掌上游戏机|computer|floor|11|3|28|7
        mds.portable.monitor|便携副屏显示器|computer|floor|13|27|45|7
        mds.receipt.printer|热敏小票打印机|computer|floor|9|9|14|7
        mds.retro.console.1|复古红白游戏机 1|computer|floor|19|12|23|7
        mds.retro.console.1.gamepad|复古游戏机手柄|computer|floor|15|2|6|7
        mds.retro.console.2|复古红白游戏机 2|computer|floor|26|5|22|7
        mds.retro.console.2.gamepad|经典复古手柄|computer|floor|20|2|8|7
        mds.retro.gaming.console.1|怀旧家用游戏机 1|computer|floor|14|5|20|7
        mds.retro.monitor|复古显像管显示器|computer|floor|66|61|62|7
        mds.rgb.mouse.pad|幻彩发光桌垫|computer|floor|39|1|30|7
        mds.security.monitor|多画面监控显示器|computer|wall|32|24|2|7
        mds.single.monitor.not.tilted.wall|平贴壁挂显示器|computer|wall|80|47|15|7
        mds.small.speakers|桌面迷你对箱|computer|floor|11|21|12|7
        mds.speaker|桌面音箱|computer|floor|27|14|10|7
        mds.speakers|立体声音箱|computer|floor|11|21|11|7
        mds.speakers.1|立体声音箱 1|computer|floor|12|19|10|7
        mds.speakers.2|立体声音箱 2|computer|floor|9|18|9|7
        mds.tripple.monitor.laptop.fixed|三联屏配笔记本支架|computer|floor|137|53|40|7
        mds.tripplemonitor|三联屏环绕显示器|computer|wall|183|35|64|7
        mds.vertical.stacked.monitors|上下双联屏显示器|computer|floor|63|89|20|7
        mds.vertical.wall.mounted.monitor|壁挂竖屏显示器|computer|wall|44|78|14|7
        mds.wall.speakers|壁挂立体声音箱对|computer|wall|19|48|18|7
        mds.wallspeaker|壁挂环绕音箱|computer|wall|21|31|18|7
        mds.webcam.1|高清摄像头 1|computer|floor|12|5|4|7
        mds.webcam.2|高清摄像头 2|computer|floor|6|8|4|7
        mds.wifi.router.1|无线路由器 1|computer|floor|20|16|15|7
        mds.wifi.router.2|无线路由器 2|computer|floor|19|17|13|7
        mds.wifi.router.3|无线路由器 3|computer|floor|22|20|25|7
        mds.wifi.router.new|高速双频路由器|computer|floor|17|14|17|7
        mds.xbox.gamepad|无线游戏手柄|computer|floor|16|5|11|7
        mds.zowie.monitor|高刷电竞显示器|computer|floor|85|51|24|7
        """,
        // light · 灯具 · 136 件
        """
        mds.angled.ladder|斜靠梯|light|floor|175|236|102|7
        mds.angled.tv|倾角壁挂电视|light|wall|85|68|72|7
        mds.bar.neon.sign|酒吧霓虹灯牌|light|wall|64|36|1|7
        mds.bedside.lamps.standing.1|立式床头台灯 1|light|floor|20|29|20|7
        mds.bedside.lamps.standing.2|立式床头台灯 2|light|floor|24|44|24|7
        mds.big.pc.lamp|大型电脑氛围灯|light|floor|80|70|31|7
        mds.cactus.led|仙人掌霓虹灯|light|floor|16|32|12|7
        mds.cangdlelamp|烛台装饰灯|light|floor|19|31|19|7
        mds.ceiling.lamp.1|吸顶灯 1|light|ceiling|56|7|56|7
        mds.ceiling.lamp.2|吸顶灯 2|light|ceiling|89|28|30|7
        mds.ceiling.lamp.3|吸顶灯 3|light|ceiling|22|27|22|7
        mds.ceiling.lamp.4|吸顶灯 4|light|ceiling|19|23|11|7
        mds.ceiling.lamp5|吸顶灯 5|light|ceiling|66|18|66|7
        mds.ceiling.lamp7|吸顶灯 7|light|ceiling|100|32|50|7
        mds.ceiling.light|现代吸顶灯|light|ceiling|98|38|12|7
        mds.chandelier.fan|枝形吊扇灯|light|ceiling|107|32|107|7
        mds.check.engine.led|引擎故障指示灯牌|light|wall|41|38|1|7
        mds.cofee.led|咖啡霓虹灯牌|light|wall|41|41|1|7
        mds.corsair.xeneon.edge|副屏触控条形显示器|light|floor|8|14|44|7
        mds.crumpled.paper|揉皱纸团|light|floor|10|9|10|7
        mds.cylinder.lamp|圆柱氛围台灯|light|floor|9|24|9|7
        mds.disassembled.phone.2|手机拆解装裱框 （2）|light|wall|45|33|1|7
        mds.dream.led|梦想字母霓虹灯|light|floor|45|23|12|7
        mds.fairy.lights.vertical|垂挂星星串灯|light|wall|109|102|1|7
        mds.flight.rig|飞行模拟支架|light|floor|181|119|111|7
        mds.flight.stick|飞行摇杆|light|floor|16|18|16|7
        mds.flight.stick.1|飞行摇杆 1|light|floor|6|21|10|7
        mds.flight.stick.2|飞行摇杆 2|light|floor|11|10|11|7
        mds.flightchair|飞行模拟座舱椅|light|floor|78|131|72|7
        mds.flightcontrols|飞行模拟节流阀|light|floor|36|12|20|7
        mds.flightsimheadset|飞行员通讯耳机|light|floor|20|8|19|7
        mds.flightsimpedals|飞行模拟脚舵|light|floor|43|11|31|7
        mds.floor.lamp|落地灯|light|floor|59|148|31|7
        mds.game.zone.led|游戏区霓虹灯牌|light|floor|1|16|74|7
        mds.gamepad.disassembled|手柄拆解展示框|light|wall|49|49|6|7
        mds.garage.lamp1|车库工矿吊灯 1|light|ceiling|86|21|10|7
        mds.garland.1|装饰彩灯串 1|light|wall|109|28|1|7
        mds.garland2|装饰彩灯串 2|light|floor|71|24|11|7
        mds.gasolineled|加油站复古灯牌|light|wall|37|42|2|7
        mds.ghost.garland|幽灵万圣节挂串|light|ceiling|1|23|105|7
        mds.hanging.paper.lantern.copy|日式纸灯笼|light|ceiling|38|36|38|7
        mds.hatled|礼帽造型霓虹灯|light|wall|31|28|1|7
        mds.heart.led.2|爱心霓虹灯 （2）|light|floor|31|46|12|7
        mds.hex.lamp|六边形奇光板|light|floor|156|12|109|7
        mds.japanese.lamp.1|和风木格台灯 1|light|floor|18|29|18|7
        mds.japanese.lamp.2|和风木格台灯 2|light|floor|18|60|18|7
        mds.japanese.symbols.led|和风文字霓虹灯|light|wall|17|95|1|7
        mds.lamp.1|台灯 1|light|ceiling|14|67|14|7
        mds.lamp.2|台灯 2|light|ceiling|19|26|19|7
        mds.lamp.hanging.1|复古吊灯 1|light|ceiling|23|45|23|7
        mds.lamp.hanging.2|复古吊灯 2|light|ceiling|17|84|15|7
        mds.lamp.hanging.3|复古吊灯 3|light|ceiling|20|63|20|7
        mds.lamp.hanging.4|复古吊灯 4|light|ceiling|6|67|5|7
        mds.lamp1|台灯 1|light|floor|34|62|34|7
        mds.lamp10|台灯 10|light|floor|18|46|33|7
        mds.lamp11|台灯 11|light|floor|66|163|65|7
        mds.lamp12|台灯 12|light|floor|48|177|48|7
        mds.lamp13|台灯 13|light|floor|19|42|19|7
        mds.lamp14|台灯 14|light|wall|22|19|2|7
        mds.lamp2|台灯 2|light|floor|25|64|25|7
        mds.lamp3|台灯 3|light|floor|30|56|30|7
        mds.lamp4|台灯 4|light|floor|70|185|68|7
        mds.lamp5|台灯 5|light|floor|45|57|45|7
        mds.lamp6|台灯 6|light|floor|15|40|28|7
        mds.lamp7|台灯 7|light|floor|19|36|19|7
        mds.lamp8|台灯 8|light|floor|39|69|39|7
        mds.lamp9|台灯 9|light|floor|62|180|62|7
        mds.lava.lamp|熔岩氛围灯|light|floor|11|44|11|7
        mds.lavalamp|熔岩氛围灯|light|floor|10|38|10|7
        mds.led.advertisement.screen|电子广告屏|light|floor|67|142|29|7
        mds.led.garage.1|车库灯带条 1|light|wall|58|22|1|7
        mds.led.garage.2|车库灯带条 2|light|floor|1|24|33|7
        mds.led.plinth.1|发光踢脚线 1|light|wall|50|8|1|7
        mds.led.plinth.2|发光踢脚线 2|light|wall|50|7|1|7
        mds.led.spotlight|轨道射灯|light|floor|23|41|22|7
        mds.led.table|发光吧台桌|light|floor|121|71|63|7
        mds.ledbat|蝙蝠造型霓虹灯|light|wall|40|22|1|7
        mds.light1|照明灯 1|light|floor|6|48|6|7
        mds.light10|照明灯 10|light|floor|1|22|80|7
        mds.light2|照明灯 2|light|floor|11|47|29|7
        mds.light3|照明灯 3|light|wall|25|25|6|7
        mds.light4|照明灯 4|light|floor|3|1|50|7
        mds.light5|照明灯 5|light|floor|1|3|50|7
        mds.light6|照明灯 6|light|wall|3|50|1|7
        mds.light7|照明灯 7|light|wall|21|56|2|7
        mds.light8|照明灯 8|light|wall|112|44|1|7
        mds.light9|照明灯 9|light|wall|266|85|1|7
        mds.line.segment.light|线性氛围灯条|light|wall|4|36|4|7
        mds.loft.lamp|工业风铁艺灯|light|ceiling|55|42|15|7
        mds.loft.lamp.2|工业风铁艺灯 2|light|wall|19|31|10|7
        mds.love.led|爱心字母霓虹灯|light|wall|42|16|1|7
        mds.moon.lamp|月球氛围台灯|light|floor|19|24|19|7
        mds.moon.wall.lamp|月食壁灯|light|wall|87|87|5|7
        mds.n3.color.led.hex|三色六边形灯板|light|wall|23|20|1|7
        mds.neon.bar|发光霓虹灯管|light|wall|59|4|4|7
        mds.neon.cloud|云朵霓虹灯|light|wall|47|25|1|7
        mds.neon.hello.sigh|问候语霓虹灯牌|light|wall|46|33|2|7
        mds.neon.light.1|霓虹造型灯 1|light|floor|1|22|36|7
        mds.neon.light.2|霓虹造型灯 2|light|wall|37|42|2|7
        mds.neon.light.3|霓虹造型灯 3|light|floor|20|92|20|7
        mds.neon.light.4|霓虹造型灯 4|light|floor|22|23|21|7
        mds.neon.moon|弯月霓虹灯|light|floor|23|43|13|7
        mds.phillips.hue.light.2|智能幻彩灯条 （2）|light|floor|22|19|18|7
        mds.pitlaneled|维修区赛车灯牌|light|wall|76|15|2|7
        mds.pixel.led.diplay.2|像素点阵屏幕 2|light|floor|13|14|7|7
        mds.pixel.led.display.fixed|壁挂像素时钟屏|light|floor|14|14|4|7
        mds.planet.led|星球霓虹灯|light|floor|44|35|12|7
        mds.product.spotlight.lamp|展品聚光射灯|light|floor|15|17|16|7
        mds.ps.symbols.light|手柄符号氛围灯|light|floor|48|14|8|7
        mds.pumkinlamp|南瓜造型台灯|light|floor|22|36|30|7
        mds.pumkinled|南瓜霓虹灯|light|wall|29|27|1|7
        mds.rgb.light.curved|弧形幻彩落地灯|light|wall|82|71|1|7
        mds.rolled.up.towel.2|卷筒毛巾 （2）|light|floor|11|10|35|7
        mds.rolled.up.towel.pyramid|叠放卷筒毛巾组|light|floor|22|19|35|7
        mds.rolled.up.yoga.matt|卷起的瑜伽垫|light|floor|20|66|19|7
        mds.screenlamp.1|显示器屏幕挂灯 1|light|floor|45|2|7|7
        mds.spiderled|蜘蛛造型霓虹灯|light|wall|27|29|1|7
        mds.spotlight|聚光灯|light|floor|52|150|45|7
        mds.standing.lamp1|立式阅读落地灯 1|light|floor|39|113|39|7
        mds.standing.lamp2|立式阅读落地灯 2|light|floor|45|118|23|7
        mds.stream.lamp|直播环形补光灯|light|floor|38|33|12|7
        mds.table.lamp|护眼台灯|light|floor|13|42|22|7
        mds.table.lamp.1|护眼台灯 1|light|floor|36|52|12|7
        mds.table.lamp.1.2|护眼台灯 1|light|floor|14|28|14|7
        mds.table.lamp.2|护眼台灯 2|light|floor|34|53|20|7
        mds.table.streamer.lamp|桌面直播补光灯|light|floor|17|57|5|7
        mds.table.string.lamp|几何线条台灯|light|floor|11|33|11|7
        mds.track.led|赛道轮廓霓虹灯|light|wall|62|35|1|7
        mds.track.light|滑轨射灯|light|ceiling|88|19|17|7
        mds.triangular.led.light|三角形奇光板|light|floor|1|17|20|7
        mds.wall.lamps.1|双头壁灯 1|light|wall|24|37|21|7
        mds.wall.lamps.2|双头壁灯 2|light|wall|13|23|13|7
        mds.wall.lamps.3|双头壁灯 3|light|wall|6|40|3|7
        mds.wall.lamps.4|双头壁灯 4|light|wall|20|25|14|7
        mds.wall.light|简约壁灯|light|wall|12|90|3|7
        mds.wall.light.2|简约壁灯 2|light|wall|13|52|6|7
        """,
        // flora · 绿植 · 79 件
        """
        mds.bag.with.greens|绿植手提袋|flora|floor|29|32|31|7
        mds.bag.with.greens.2|绿植手提袋 （2）|flora|floor|29|41|31|7
        mds.christmass.tree.1|圣诞树 1|flora|floor|130|159|122|7
        mds.christmass.tree.2|圣诞树 2|flora|floor|37|81|40|7
        mds.christmass.tree.3|圣诞树 3|flora|floor|131|161|123|7
        mds.flower1|盆栽花卉 1|flora|floor|63|73|68|7
        mds.flower10|盆栽花卉 10|flora|floor|32|67|31|7
        mds.flower11|盆栽花卉 11|flora|floor|19|23|16|7
        mds.flower13|盆栽花卉 13|flora|floor|53|59|51|7
        mds.flower14|盆栽花卉 14|flora|floor|36|27|35|7
        mds.flower15|盆栽花卉 15|flora|floor|54|80|46|7
        mds.flower17|盆栽花卉 17|flora|floor|26|57|27|7
        mds.flower18|盆栽花卉 18|flora|floor|35|27|39|7
        mds.flower19|盆栽花卉 19|flora|floor|50|58|48|7
        mds.flower2|盆栽花卉 2|flora|floor|71|163|71|7
        mds.flower21|盆栽花卉 21|flora|floor|36|76|35|7
        mds.flower22|盆栽花卉 22|flora|floor|21|66|23|7
        mds.flower24|盆栽花卉 24|flora|floor|71|168|71|7
        mds.flower25|盆栽花卉 25|flora|floor|58|102|56|7
        mds.flower26|盆栽花卉 26|flora|floor|54|134|46|7
        mds.flower27|盆栽花卉 27|flora|floor|71|105|60|7
        mds.flower28|盆栽花卉 28|flora|floor|20|40|17|7
        mds.flower4|盆栽花卉 4|flora|floor|26|57|27|7
        mds.flower5|盆栽花卉 5|flora|floor|20|41|23|7
        mds.flower6|盆栽花卉 6|flora|floor|54|79|46|7
        mds.flower7|盆栽花卉 7|flora|floor|58|116|56|7
        mds.flower8|盆栽花卉 8|flora|floor|55|138|65|7
        mds.flower9|盆栽花卉 9|flora|floor|32|86|31|7
        mds.flowers.vase|鲜花插花瓶|flora|floor|18|19|18|7
        mds.grass.tile|草坪地砖|flora|wall|112|77|12|7
        mds.grasscarpet|仿真草坪地毯|flora|floor|63|3|119|7
        mds.hanging.leaves.plant.1|垂蔓绿植盆栽 1|flora|wall|98|136|18|7
        mds.hanging.plant|空中吊兰盆栽|flora|wall|45|41|21|7
        mds.hanging.plant.1|空中吊兰盆栽 1|flora|wall|22|49|23|7
        mds.hanging.plant.2|空中吊兰盆栽 2|flora|ceiling|43|68|39|7
        mds.hanging.plant.3|空中吊兰盆栽 3|flora|wall|30|40|29|7
        mds.hanging.plant.4|空中吊兰盆栽 4|flora|wall|32|46|31|7
        mds.hanging.plant.5|空中吊兰盆栽 5|flora|wall|43|43|14|7
        mds.homemade.greens|室内微景观绿植盒|flora|floor|24|11|13|7
        mds.ikebana.flower.vase|日式花道花瓶|flora|floor|36|53|27|7
        mds.ikebana.flower.vase.2.copy|日式花道陶瓶|flora|floor|37|58|39|7
        mds.metal.grid.with.leaves|藤蔓金属网格墙|flora|wall|52|29|8|7
        mds.miniature.plant|拇指盆栽|flora|floor|18|20|21|7
        mds.plant.1|绿植盆栽 1|flora|floor|31|34|18|7
        mds.plant.10|绿植盆栽 10|flora|floor|71|158|73|7
        mds.plant.2|绿植盆栽 2|flora|floor|29|27|29|7
        mds.plant.3|绿植盆栽 3|flora|floor|85|140|84|7
        mds.plant.4|绿植盆栽 4|flora|floor|26|25|18|7
        mds.plant.5|绿植盆栽 5|flora|floor|21|66|16|7
        mds.plant.6|绿植盆栽 6|flora|floor|30|36|23|7
        mds.plant.7|绿植盆栽 7|flora|floor|32|29|32|7
        mds.plant.8|绿植盆栽 8|flora|floor|43|42|38|7
        mds.plant.9|绿植盆栽 9|flora|floor|56|126|60|7
        mds.plant.for.kitchen.1|厨房香草盆栽 1|flora|floor|57|48|59|7
        mds.plant.for.kitchen.2|厨房香草盆栽 2|flora|floor|27|42|22|7
        mds.plant.for.kitchen.3|厨房香草盆栽 3|flora|floor|41|41|35|7
        mds.plant.with.hanging.leaves|垂叶常春藤盆栽|flora|floor|25|107|35|7
        mds.plant.with.vines.1|爬藤绿萝盆栽 1|flora|floor|44|87|52|7
        mds.plant.with.vines.2|爬藤绿萝盆栽 2|flora|floor|37|109|63|7
        mds.plant1|绿植盆栽 1|flora|floor|25|44|25|7
        mds.plant2|绿植盆栽 2|flora|floor|71|68|70|7
        mds.plant3|绿植盆栽 3|flora|floor|22|18|19|7
        mds.plant3.2|绿植盆栽 3 （2）|flora|floor|38|78|40|7
        mds.plant4|绿植盆栽 4|flora|floor|15|35|15|7
        mds.plant7|绿植盆栽 7|flora|floor|14|35|14|7
        mds.pumpkin.candy.basket|南瓜糖果篮|flora|floor|35|36|30|7
        mds.pumpkinpillow|南瓜造型抱枕|flora|floor|55|32|32|7
        mds.pumpkins.wall.2|万圣节南瓜墙贴 （2）|flora|wall|26|22|7|7
        mds.shelf.for.plants|多层花架|flora|floor|32|85|32|7
        mds.small.plants.1|桌面迷你绿植组 1|flora|floor|23|30|23|7
        mds.small.plants.2|桌面迷你绿植组 2|flora|floor|29|26|30|7
        mds.small.plants.3|桌面迷你绿植组 3|flora|floor|15|25|15|7
        mds.small.plants.4|桌面迷你绿植组 4|flora|floor|52|27|22|7
        mds.small.plants.5|桌面迷你绿植组 5|flora|floor|21|23|20|7
        mds.tree.shelf|树形书架|flora|wall|114|34|24|7
        mds.tree.toy.1.ball|圣诞彩球挂件|flora|floor|15|16|15|7
        mds.tree.toy.2.ball|圣诞金球挂件|flora|floor|15|16|15|7
        mds.vegetables.crate.eggplant|茄子木筐|flora|floor|44|15|35|7
        mds.wicker.basket.plant|藤编花篮绿植|flora|floor|23|24|25|7
        """,
        // textile · 织物 · 73 件
        """
        mds.air.freshener.automatic|自动香薰喷雾机|textile|wall|6|15|6|7
        mds.amateur.telescope|天文望远镜|textile|floor|70|110|93|7
        mds.automatic.machine|自动售货机|textile|floor|56|45|26|7
        mds.barber.mat|理发店防滑垫|textile|floor|89|1|51|7
        mds.carpet.1|地毯 1|textile|floor|95|1|150|7
        mds.carpet.2|地毯 2|textile|floor|160|1|160|7
        mds.carpet.3|地毯 3|textile|floor|198|1|147|7
        mds.carpet1|地毯 1|textile|floor|42|1|48|7
        mds.carpet10|地毯 10|textile|floor|66|1|66|7
        mds.carpet11|地毯 11|textile|floor|79|1|79|7
        mds.carpet12|地毯 12|textile|floor|250|2|250|7
        mds.carpet13|地毯 13|textile|floor|450|2|450|7
        mds.carpet14|地毯 14|textile|floor|300|1|300|7
        mds.carpet15|地毯 15|textile|floor|100|1|100|7
        mds.carpet2|地毯 2|textile|floor|42|1|90|7
        mds.carpet3|地毯 3|textile|floor|42|1|90|7
        mds.carpet4|地毯 4|textile|floor|115|1|186|7
        mds.carpet5|地毯 5|textile|floor|258|1|277|7
        mds.carpet6|地毯 6|textile|floor|130|1|59|7
        mds.carpet7|地毯 7|textile|floor|116|1|37|7
        mds.carpet8|地毯 8|textile|floor|180|1|180|7
        mds.carpet9|地毯 9|textile|floor|79|1|79|7
        mds.chair.pillow|椅背靠垫|textile|floor|42|5|39|7
        mds.christmaspillow|圣诞主题抱枕|textile|floor|25|25|39|7
        mds.clothes.on.hook.1|挂钩衣物 1|textile|wall|23|72|18|7
        mds.clothes.on.hook.2|挂钩衣物 2|textile|wall|43|110|17|7
        mds.clothes.on.hook.3|挂钩衣物 3|textile|wall|39|65|9|7
        mds.clothes.on.hook.4|挂钩衣物 4|textile|wall|8|50|7|7
        mds.clothes1|叠放衣物 1|textile|floor|37|10|37|7
        mds.clothes10|叠放衣物 10|textile|floor|37|10|37|7
        mds.clothes11|叠放衣物 11|textile|floor|31|13|31|7
        mds.clothes2|叠放衣物 2|textile|floor|31|10|31|7
        mds.clothes3|叠放衣物 3|textile|floor|35|14|34|7
        mds.clothes4|叠放衣物 4|textile|floor|37|10|37|7
        mds.clothes5|叠放衣物 5|textile|floor|33|14|32|7
        mds.clothes6|叠放衣物 6|textile|floor|33|14|36|7
        mds.clothes7|叠放衣物 7|textile|floor|64|7|48|7
        mds.clothes8|叠放衣物 8|textile|floor|31|13|31|7
        mds.clothes9|叠放衣物 9|textile|floor|32|14|32|7
        mds.curtains.1|落地窗帘 1|textile|wall|148|137|11|7
        mds.curtains.10|落地窗帘 10|textile|wall|188|195|22|7
        mds.curtains.2|落地窗帘 2|textile|wall|168|168|11|7
        mds.curtains.6|落地窗帘 6|textile|wall|156|195|21|7
        mds.curtains.7|落地窗帘 7|textile|wall|221|195|23|7
        mds.curtains.8|落地窗帘 8|textile|wall|107|130|9|7
        mds.curtains.9|落地窗帘 9|textile|wall|138|118|5|7
        mds.curtains1|落地窗帘 1|textile|wall|116|195|25|7
        mds.curtains2|落地窗帘 2|textile|wall|231|195|30|7
        mds.curtains3|落地窗帘 3|textile|wall|231|192|29|7
        mds.curtains4|落地窗帘 4|textile|wall|328|195|33|7
        mds.curtains5|落地窗帘 5|textile|wall|93|91|9|7
        mds.cylinder.cushion|圆柱长抱枕|textile|floor|68|20|20|7
        mds.floor.pillow|落地坐垫|textile|floor|73|26|72|7
        mds.fluffy.carpet.round|圆形长绒地毯|textile|floor|100|3|100|7
        mds.fluffy.carpet.square|方形长绒地毯|textile|floor|100|3|100|7
        mds.ghostpillow|小幽灵抱枕|textile|floor|32|33|33|7
        mds.hang.with.clothes.1|挂衣杆套装 1|textile|wall|119|89|39|7
        mds.hang.with.clothes.2|挂衣杆套装 2|textile|wall|100|95|21|7
        mds.hang.with.clothes.3|挂衣杆套装 3|textile|wall|99|88|29|7
        mds.matress.bed|软垫床垫床|textile|floor|162|76|231|7
        mds.mattress.1|独立床垫 1|textile|floor|182|25|136|7
        mds.mattress.2|独立床垫 2|textile|floor|82|5|178|7
        mds.neck.pillow|护颈环抱枕|textile|floor|34|8|27|7
        mds.pillow|舒适抱枕|textile|floor|64|14|59|7
        mds.pillow.with.ghosts|幽灵印花抱枕|textile|floor|64|32|32|7
        mds.rubber.carpet|防滑橡胶地垫|textile|floor|115|1|165|7
        mds.rubbercarpet|防滑橡胶地垫|textile|floor|171|1|109|7
        mds.rug.entrance.mat|入户迎宾地垫|textile|floor|94|1|50|7
        mds.sofapillow.2|沙发方抱枕 （2）|textile|floor|60|34|63|7
        mds.stool.with.a.cushion|软垫圆凳|textile|floor|32|56|32|7
        mds.vegetables.crate.tomato|番茄木筐|textile|floor|44|17|35|7
        mds.wheelpillow|轮胎造型抱枕|textile|floor|79|32|80|7
        mds.zabuton.cushion|日式榻榻米坐垫|textile|floor|55|7|53|7
        """,
        // wallDecor · 墙面装饰 · 146 件
        """
        mds.acustic.foam.new|吸音隔音棉|wallDecor|wall|100|100|3|7
        mds.badminton.rocket|羽毛球拍|wallDecor|wall|25|87|4|7
        mds.big.wall.clock|大号挂钟|wallDecor|wall|85|91|3|7
        mds.big.wall.clock.2|大号挂钟 2|wallDecor|wall|85|88|1|7
        mds.boat.steering.wheel|船舵方向盘|wallDecor|wall|56|39|4|7
        mds.boiler.round|圆柱形热水器|wallDecor|wall|46|78|44|7
        mds.boiler.square|方形热水器|wallDecor|wall|42|88|22|7
        mds.cap2|棒球帽 2|wallDecor|wall|20|27|13|7
        mds.car.in.frame.1.2|跑车装裱挂画 1 （2）|wallDecor|wall|28|39|6|7
        mds.car.in.frame.2.2|跑车装裱挂画 2 （2）|wallDecor|wall|28|39|6|7
        mds.carton.bag.with.badge|徽章礼品纸袋|wallDecor|floor|19|23|8|7
        mds.christmas.wreath.6|圣诞花环 （6）|wallDecor|wall|42|50|17|7
        mds.circle.image.frame|圆形相框|wallDecor|wall|125|125|6|7
        mds.clock1|时钟 1|wallDecor|wall|47|14|7|7
        mds.clock2|时钟 2|wallDecor|wall|47|16|7|7
        mds.clock3|时钟 3|wallDecor|wall|45|45|3|7
        mds.clock4|时钟 4|wallDecor|wall|59|22|3|7
        mds.corkboard|软木留言板|wallDecor|wall|105|83|3|7
        mds.coushion2|软垫抱枕 2|wallDecor|wall|62|25|19|7
        mds.custom.flag.on.the.wall|壁挂装饰旗帜|wallDecor|wall|98|67|3|7
        mds.custompicture1|艺术装饰挂画 1|wallDecor|wall|30|50|2|7
        mds.custompicture2|艺术装饰挂画 2|wallDecor|wall|50|30|2|7
        mds.custompicture3|艺术装饰挂画 3|wallDecor|wall|53|50|2|7
        mds.customtshirt|印花文化衫|wallDecor|wall|52|52|4|7
        mds.dartboard|壁挂飞镖盘|wallDecor|wall|49|49|13|7
        mds.diagonal.wooden.pattern.2|斜纹木饰面墙板 （2）|wallDecor|wall|75|75|2|7
        mds.dream.catcher|捕梦网挂饰|wallDecor|wall|25|50|4|7
        mds.eiling.plinth.1|吊顶石膏顶角线 1|wallDecor|wall|125|10|8|7
        mds.eiling.plinth.1.in|内角石膏顶角线|wallDecor|wall|10|10|10|7
        mds.eiling.plinth.2|吊顶石膏顶角线 2|wallDecor|wall|150|12|9|7
        mds.eiling.plinth.2.in|双层内角顶角线|wallDecor|wall|12|12|12|7
        mds.floater|救生圈挂饰|wallDecor|wall|44|54|7|7
        mds.gerliandpumk.3|南瓜彩灯串 （3）|wallDecor|wall|229|47|10|7
        mds.go.kart|卡丁车|wallDecor|floor|97|71|144|7
        mds.hanging.sale.banner|悬挂促销吊旗|wallDecor|ceiling|20|47|1|7
        mds.happy.halloween|万圣节快乐灯牌|wallDecor|wall|151|52|1|7
        mds.heart|爱心摆件|wallDecor|floor|25|3|25|7
        mds.hobby30|手工艺工具组 30|wallDecor|wall|72|26|17|7
        mds.hobby31|手工艺工具组 31|wallDecor|wall|85|31|20|7
        mds.hobby4|手工艺工具组 4|wallDecor|wall|138|37|39|7
        mds.hobby51|手工艺工具组 51|wallDecor|wall|40|125|8|7
        mds.hobby53|手工艺工具组 53|wallDecor|wall|32|92|10|7
        mds.hobby54|手工艺工具组 54|wallDecor|wall|37|122|5|7
        mds.hobby56|手工艺工具组 56|wallDecor|wall|39|117|8|7
        mds.hobby59|手工艺工具组 59|wallDecor|wall|140|66|18|7
        mds.hood.1|抽油烟机 1|wallDecor|wall|60|50|40|7
        mds.hood.2.hidden|隐藏式抽油烟机|wallDecor|wall|68|89|27|7
        mds.infoboard|信息公告牌|wallDecor|wall|50|70|2|7
        mds.item.organiser|桌面杂物收纳格|wallDecor|wall|50|54|17|7
        mds.juice.carton|鲜榨果汁盒|wallDecor|floor|10|31|10|7
        mds.kanban.board.with.markers|看板白板与马克笔|wallDecor|wall|106|77|1|7
        mds.live|直播灯牌|wallDecor|wall|43|22|2|7
        mds.maple.syrup|枫糖浆瓶|wallDecor|floor|12|22|6|7
        mds.metal.grid|金属网格照片墙|wallDecor|wall|65|65|2|7
        mds.old.frame|复古雕花相框|wallDecor|wall|50|74|7|7
        mds.other2|杂物摆件 2|wallDecor|wall|202|158|22|7
        mds.photo.camera|单反照相机|wallDecor|floor|15|11|19|7
        mds.photo.lens.small|定焦相机镜头|wallDecor|floor|8|14|8|7
        mds.photo.lense.big|长焦相机镜头|wallDecor|floor|10|24|10|7
        mds.picture.001|装饰挂画 001|wallDecor|wall|79|100|3|7
        mds.picture.002|装饰挂画 002|wallDecor|wall|139|175|5|7
        mds.picture.003|装饰挂画 003|wallDecor|wall|72|104|1|7
        mds.picture.004|装饰挂画 004|wallDecor|wall|48|74|1|7
        mds.picture.005|装饰挂画 005|wallDecor|wall|126|126|8|7
        mds.picture.006|装饰挂画 006|wallDecor|wall|100|155|4|7
        mds.picture.007|装饰挂画 007|wallDecor|wall|77|107|4|7
        mds.picture.008|装饰挂画 008|wallDecor|wall|100|155|4|7
        mds.picture.009|装饰挂画 009|wallDecor|wall|85|100|4|7
        mds.picture.010|装饰挂画 010|wallDecor|wall|54|38|2|7
        mds.picture.011|装饰挂画 011|wallDecor|wall|54|38|2|7
        mds.picture.012|装饰挂画 012|wallDecor|wall|45|54|2|7
        mds.picture.013|装饰挂画 013|wallDecor|wall|56|81|3|7
        mds.picture.014|装饰挂画 014|wallDecor|wall|76|79|3|7
        mds.picture.015|装饰挂画 015|wallDecor|wall|98|31|3|7
        mds.picture.016|装饰挂画 016|wallDecor|wall|84|94|4|7
        mds.picture.017|装饰挂画 017|wallDecor|wall|55|62|3|7
        mds.picture.018|装饰挂画 018|wallDecor|wall|35|39|2|7
        mds.picture.019|装饰挂画 019|wallDecor|wall|72|86|3|7
        mds.picture.020|装饰挂画 020|wallDecor|wall|122|146|5|7
        mds.picture.021|装饰挂画 021|wallDecor|wall|57|58|3|7
        mds.picture.022|装饰挂画 022|wallDecor|wall|78|58|3|7
        mds.picture.023|装饰挂画 023|wallDecor|wall|56|174|4|7
        mds.picture.024|装饰挂画 024|wallDecor|wall|63|65|5|7
        mds.picture.025|装饰挂画 025|wallDecor|wall|66|66|2|7
        mds.picture.027|装饰挂画 027|wallDecor|wall|55|62|4|7
        mds.picture.029|装饰挂画 029|wallDecor|wall|38|45|3|7
        mds.picture.031|装饰挂画 031|wallDecor|wall|57|42|3|7
        mds.picture.032|装饰挂画 032|wallDecor|wall|42|42|3|7
        mds.picture.034|装饰挂画 034|wallDecor|wall|147|88|3|7
        mds.picture.035|装饰挂画 035|wallDecor|wall|50|63|3|7
        mds.picture.036|装饰挂画 036|wallDecor|wall|139|175|5|7
        mds.picture.037|装饰挂画 037|wallDecor|wall|72|104|2|7
        mds.picture.038|装饰挂画 038|wallDecor|wall|48|74|2|7
        mds.picture.039|装饰挂画 039|wallDecor|wall|116|116|6|7
        mds.picture.040|装饰挂画 040|wallDecor|wall|100|155|4|7
        mds.picture.043|装饰挂画 043|wallDecor|wall|139|175|5|7
        mds.picture.044|装饰挂画 044|wallDecor|wall|72|86|5|7
        mds.picture.045|装饰挂画 045|wallDecor|wall|75|103|4|7
        mds.picture.046|装饰挂画 046|wallDecor|wall|163|105|4|7
        mds.picture.050|装饰挂画 050|wallDecor|wall|56|81|4|7
        mds.picture.051|装饰挂画 051|wallDecor|wall|56|81|4|7
        mds.picture.052|装饰挂画 052|wallDecor|wall|76|79|4|7
        mds.picture.055|装饰挂画 055|wallDecor|wall|63|65|5|7
        mds.picture.056|装饰挂画 056|wallDecor|wall|57|68|4|7
        mds.picture.057|装饰挂画 057|wallDecor|wall|147|82|6|7
        mds.picture.058|装饰挂画 058|wallDecor|wall|156|87|6|7
        mds.picture.059|装饰挂画 059|wallDecor|wall|55|79|3|7
        mds.picture.060|装饰挂画 060|wallDecor|wall|153|98|1|7
        mds.picture.061|装饰挂画 061|wallDecor|wall|55|79|3|7
        mds.pictures.026|组合照片墙 026|wallDecor|wall|39|48|2|7
        mds.pictures.028|组合照片墙 028|wallDecor|wall|106|128|2|7
        mds.pictures.041|组合照片墙 041|wallDecor|wall|60|91|3|7
        mds.pictures.054|组合照片墙 054|wallDecor|wall|56|174|6|7
        mds.plinth.3|踢脚线 3|wallDecor|wall|50|5|2|7
        mds.plinth.3.in|内转角踢脚线|wallDecor|wall|3|5|3|7
        mds.poster|艺术海报|wallDecor|wall|38|46|2|7
        mds.pyramid|金字塔摆件|wallDecor|wall|60|60|60|7
        mds.radiator.1|暖气片 1|wallDecor|wall|88|55|10|7
        mds.radiator.2|暖气片 2|wallDecor|wall|96|49|6|7
        mds.retro.radiator|铸铁复古暖气片|wallDecor|wall|81|52|8|7
        mds.rgb.mountain|山峰造型幻彩灯板|wallDecor|wall|79|27|1|7
        mds.road.sign.1|复古交通路牌 1|wallDecor|wall|39|39|1|7
        mds.road.sign.2|复古交通路牌 2|wallDecor|wall|38|36|1|7
        mds.road.sign.3|复古交通路牌 3|wallDecor|wall|23|32|1|7
        mds.road.sign.4|复古交通路牌 4|wallDecor|wall|42|42|1|7
        mds.rolling.utility.cart|移动多层手推车|wallDecor|floor|42|66|29|7
        mds.room.devider|折叠屏风隔断|wallDecor|wall|154|184|4|7
        mds.security.camera.2|安防监控摄像头 （2）|wallDecor|wall|28|19|11|7
        mds.shirt.on.hook|挂钩衬衫|wallDecor|wall|30|68|13|7
        mds.shopping.cart|超市手推购物车|wallDecor|floor|51|48|75|7
        mds.small.wall.clock|小号静音挂钟|wallDecor|wall|32|32|4|7
        mds.snow.shovel|清雪铲|wallDecor|wall|22|94|12|7
        mds.snowflake.2|雪花挂饰 （2）|wallDecor|wall|15|15|1|7
        mds.steel.pipe|工业钢管|wallDecor|wall|200|21|21|7
        mds.store.signboard|店铺灯箱招牌|wallDecor|wall|46|37|9|7
        mds.switch1|墙面开关面板 1|wallDecor|wall|8|8|3|7
        mds.switch2|墙面开关面板 2|wallDecor|wall|8|14|3|7
        mds.tennis.rocket|网球拍|wallDecor|wall|27|70|4|7
        mds.ventilation.pipe.2|新风通风管道 （2）|wallDecor|wall|74|14|25|7
        mds.vinyl.in.frame|装裱黑胶唱片|wallDecor|wall|37|47|3|7
        mds.vinyl.no.frame|裸装黑胶唱片墙贴|wallDecor|wall|28|28|1|7
        mds.wainscoting.1|法式护墙板 1|wallDecor|wall|79|79|1|7
        mds.wainscoting.2|法式护墙板 2|wallDecor|wall|41|86|2|7
        mds.wooden.frame.with.paper|木框海报画|wallDecor|wall|69|96|3|7
        mds.wooden.rolling.cart|实木移动餐车|wallDecor|floor|71|63|40|7
        mds.wreath.of.thorns|荆棘花环摆件|wallDecor|wall|55|44|13|7
        """,
        // sanitary · 卫浴 · 56 件
        """
        mds.barber.shop.mirror.001|理发店化妆镜 001|sanitary|wall|42|82|3|7
        mds.barber.shop.mirror.2|理发店化妆镜 2|sanitary|wall|51|130|3|7
        mds.bath.1|浴缸 1|sanitary|floor|168|73|75|7
        mds.bath.3.corner|转角浴缸|sanitary|floor|151|57|105|7
        mds.bath2|浴缸 2|sanitary|floor|169|60|80|7
        mds.bath4|浴缸 4|sanitary|floor|186|136|98|7
        mds.bathroom.shelf|浴室置物架|sanitary|floor|97|172|44|7
        mds.bathroom.shelf.1|浴室置物架 1|sanitary|wall|50|4|18|7
        mds.bathroom.shelf.2|浴室置物架 2|sanitary|wall|24|5|24|7
        mds.bathroom.shelf.3|浴室置物架 3|sanitary|wall|33|13|16|7
        mds.bathroom.table|浴室洗手台|sanitary|floor|125|98|55|7
        mds.bathroom.wall.cabinet.1|浴室壁挂镜柜 1|sanitary|wall|60|82|20|7
        mds.bathroom.wall.cabinet.2.2|浴室壁挂镜柜 2 （2）|sanitary|wall|60|76|28|7
        mds.beige.sink.cabinet|米色水槽橱柜|sanitary|floor|58|119|72|7
        mds.fish.eye.mirror|广角凸面镜|sanitary|wall|61|61|7|7
        mds.graffite.sink.cabinet|石墨灰水槽橱柜|sanitary|floor|72|97|58|7
        mds.hanging.toilet.paper|壁挂卷纸架|sanitary|wall|14|21|10|7
        mds.hygienic.shower|妇洗器喷枪|sanitary|wall|8|55|7|7
        mds.liquid.soap|洗手液按压瓶|sanitary|floor|8|17|8|7
        mds.mirror.1|化妆镜 1|sanitary|wall|50|40|2|7
        mds.mirror.2|化妆镜 2|sanitary|wall|50|50|1|7
        mds.plant.for.bathroom.1|浴室耐阴绿植 1|sanitary|floor|19|44|18|7
        mds.plant.for.bathroom.2|浴室耐阴绿植 2|sanitary|floor|21|50|22|7
        mds.plant.for.bathroom.3|浴室耐阴绿植 3|sanitary|floor|42|44|39|7
        mds.shower.1|淋浴花洒 1|sanitary|wall|53|173|20|7
        mds.shower.2|淋浴花洒 2|sanitary|wall|48|128|41|7
        mds.shower.3|淋浴花洒 3|sanitary|wall|53|173|20|7
        mds.shower.cabin.1|玻璃淋浴房 1|sanitary|floor|90|190|90|7
        mds.shower.cabin.2|玻璃淋浴房 2|sanitary|floor|86|196|89|7
        mds.shower.cabin.3|玻璃淋浴房 3|sanitary|floor|86|196|90|7
        mds.shower.ceiling|顶喷花洒|sanitary|ceiling|40|29|27|7
        mds.shower.gel.2|沐浴露瓶 （2）|sanitary|floor|7|17|4|7
        mds.sink.cabinet.1|洗手台浴室柜 1|sanitary|floor|121|92|46|7
        mds.sink.cabinet.2|洗手台浴室柜 2|sanitary|wall|93|64|49|7
        mds.sink.cabinet.3|洗手台浴室柜 3|sanitary|wall|93|31|35|7
        mds.sink.cabinet.3.add.part|浴室柜延伸侧柜|sanitary|floor|26|9|26|7
        mds.sink.cabinet.4|洗手台浴室柜 4|sanitary|floor|163|73|62|7
        mds.sink.cabinet.4.add.part|洗手台增高配件|sanitary|floor|45|11|36|7
        mds.sink.cabinet.5|洗手台浴室柜 5|sanitary|wall|60|47|45|7
        mds.sink.placeable.1|独立陶瓷洗手盆 1|sanitary|floor|60|14|42|7
        mds.sink.standing|立柱式洗手盆|sanitary|floor|58|91|51|7
        mds.soap|手工香皂|sanitary|floor|11|2|7|7
        mds.soap.dish|沥水皂盒|sanitary|floor|15|2|10|7
        mds.stack.of.towels|叠放浴巾组|sanitary|floor|28|24|41|7
        mds.standing.mirror|全身落地镜|sanitary|floor|23|22|9|7
        mds.toilet.1|智能马桶 1|sanitary|floor|35|74|74|7
        mds.toilet.2|智能马桶 2|sanitary|floor|40|81|65|7
        mds.toilet.3.2|智能马桶 3 （2）|sanitary|wall|50|33|35|7
        mds.toilet.button|马桶冲水面板|sanitary|wall|16|20|1|7
        mds.toilet.paper|卷筒卫生纸|sanitary|floor|14|9|14|7
        mds.towel|纯棉毛巾|sanitary|floor|28|8|41|7
        mds.towel.dryer|电热毛巾架|sanitary|wall|53|70|10|7
        mds.towel.dryer2|电热毛巾架 2|sanitary|wall|53|69|17|7
        mds.towel.on.a.hook|挂钩擦手巾|sanitary|wall|19|50|18|7
        mds.towel.on.bar|横杆挂毛巾|sanitary|wall|72|63|32|7
        mds.towel.on.wall|壁挂毛巾|sanitary|wall|29|17|17|7
        """,
        // kitchen · 厨房 · 80 件
        """
        mds.beige.dishwasher|米色洗碗机|kitchen|floor|54|75|58|7
        mds.beige.oven.1|米色嵌入式烤箱 1|kitchen|floor|54|75|58|7
        mds.beige.oven.2|米色嵌入式烤箱 2|kitchen|floor|58|75|72|7
        mds.box.coffee.table|箱式茶几|kitchen|floor|50|30|64|7
        mds.brick.panel|文化砖墙板|kitchen|wall|75|77|1|7
        mds.brick.wall.panel|复古砖纹护墙板|kitchen|wall|104|68|2|7
        mds.cafe.coffee.cup|咖啡馆马克杯|kitchen|floor|13|19|13|7
        mds.cafe.coffee.cup.stacked|叠放咖啡杯|kitchen|floor|12|38|12|7
        mds.candypot|糖果玻璃罐|kitchen|floor|37|37|38|7
        mds.coffee|热咖啡|kitchen|floor|25|3|25|7
        mds.coffee.bag|咖啡豆包装袋|kitchen|floor|10|26|14|7
        mds.coffee.bag.small|小袋精品咖啡豆|kitchen|floor|6|18|12|7
        mds.coffee.cup|咖啡杯|kitchen|floor|10|10|10|7
        mds.coffee.cup.1|咖啡杯 1|kitchen|floor|12|23|12|7
        mds.coffee.cup.2|咖啡杯 2|kitchen|floor|15|21|15|7
        mds.coffee.plate|咖啡杯碟|kitchen|floor|17|1|17|7
        mds.coffee.plate.stack|叠放咖啡碟|kitchen|floor|17|4|17|7
        mds.coffee.pot|摩卡咖啡壶|kitchen|floor|17|17|15|7
        mds.coffee.scales|手冲咖啡电子秤|kitchen|floor|21|3|16|7
        mds.coffee.table|现代茶几|kitchen|floor|56|25|56|7
        mds.coffee.table.1|现代茶几 1|kitchen|floor|90|31|62|7
        mds.coffee.table.2|现代茶几 2|kitchen|floor|80|31|80|7
        mds.coffee.vending.machine|自助咖啡贩卖机|kitchen|floor|59|149|50|7
        mds.coffeegrinderautomatic|全自动磨豆机|kitchen|floor|20|62|35|7
        mds.controlpanel1|中控面板 1|kitchen|floor|9|14|18|7
        mds.controlpanel2|中控面板 2|kitchen|floor|15|4|21|7
        mds.controlpanel3|中控面板 3|kitchen|floor|27|11|17|7
        mds.controlpanel4|中控面板 4|kitchen|floor|11|3|15|7
        mds.cutting.board.clean|实木切菜板|kitchen|floor|35|3|35|7
        mds.cutting.board.wall.2|壁挂实木砧板 （2）|kitchen|wall|31|45|4|7
        mds.cutting.board.with.bread|面包木托盘|kitchen|floor|35|11|35|7
        mds.drink.fridge|透明门饮料冰柜|kitchen|floor|49|144|48|7
        mds.drip.coffee.2.4|手冲咖啡滤杯壶 2 （4）|kitchen|floor|34|49|27|7
        mds.electrical.panel.2|配电箱 （2）|kitchen|wall|50|34|33|7
        mds.electrical.panel.closed|闭门配电箱|kitchen|wall|30|34|12|7
        mds.fridge.small|小型单门冰箱|kitchen|floor|63|85|59|7
        mds.fridge.tall|高立式双门冰箱|kitchen|floor|57|194|64|7
        mds.gamer.fridge|电竞能量饮料冰箱|kitchen|floor|38|36|18|7
        mds.graffite.dishwasher|石墨灰洗碗机|kitchen|floor|58|79|54|7
        mds.graffite.oven.1|石墨灰烤箱 1|kitchen|floor|58|79|54|7
        mds.graffite.oven.2|石墨灰烤箱 2|kitchen|floor|58|79|72|7
        mds.handpan|手碟打击乐器|kitchen|floor|48|23|48|7
        mds.hanging.pot.with.plant.1|悬挂陶盆绿植 1|kitchen|wall|41|41|21|7
        mds.hanging.pot.with.plant.2|悬挂陶盆绿植 2|kitchen|wall|40|52|26|7
        mds.kettle|烧水壶|kitchen|floor|15|18|30|7
        mds.kettle.2|烧水壶 2|kitchen|floor|14|15|21|7
        mds.kettle.classic.2|复古鸣笛水壶 （2）|kitchen|floor|27|24|24|7
        mds.kettle.electro.2|电热水壶 （2）|kitchen|floor|24|26|16|7
        mds.kettle.from.tea.set|茶具泡茶壶|kitchen|floor|25|27|29|7
        mds.loft.coffee.table|工业风铁艺茶几|kitchen|floor|99|35|50|7
        mds.microwave|微波炉|kitchen|floor|50|27|34|7
        mds.mini.fridge|迷你小冰箱|kitchen|floor|40|54|42|7
        mds.mocha.pot|八角摩卡壶|kitchen|floor|13|25|20|7
        mds.multicooker.2|多功能电饭煲 （2）|kitchen|floor|27|21|36|7
        mds.n3d.cubes.wall.panel|立体方块护墙板|kitchen|wall|97|97|4|7
        mds.n3d.wall.panel.1.2|立体纹理护墙板 1 （2）|kitchen|wall|60|60|2|7
        mds.n3d.wall.panel.2|立体纹理护墙板 2|kitchen|wall|40|40|1|7
        mds.pan.place|平底锅收纳架|kitchen|floor|53|6|28|7
        mds.pan.wall|壁挂平底锅|kitchen|wall|28|52|10|7
        mds.pancakes|松饼果盘|kitchen|floor|23|9|23|7
        mds.portable.stove|卡式便携炉|kitchen|floor|26|4|33|7
        mds.pot.1|陶瓷花盆 1|kitchen|floor|37|18|26|7
        mds.pot.2|陶瓷花盆 2|kitchen|floor|28|17|22|7
        mds.sakura.pot|樱花盆景|kitchen|floor|32|55|32|7
        mds.spice.organizer|调料瓶收纳架|kitchen|floor|16|19|16|7
        mds.spices.bottle|玻璃调味瓶|kitchen|floor|5|10|5|7
        mds.stove.placable.default|燃气灶台|kitchen|floor|58|5|52|7
        mds.stove.placable.electro|电磁炉灶台|kitchen|floor|59|1|52|7
        mds.stove.placeable.mini|迷你双眼灶台|kitchen|floor|29|3|51|7
        mds.toaster|多士烤面包机|kitchen|floor|20|15|28|7
        mds.vegetables.crate.potato|土豆木筐|kitchen|floor|44|13|35|7
        mds.wall.panel.2|装饰护墙板 （2）|kitchen|wall|206|144|1|7
        mds.wine.fridge.fixed|恒温红酒柜|kitchen|floor|53|74|52|7
        mds.wood.panels.1|实木格栅护墙板 1|kitchen|wall|76|96|1|7
        mds.wood.panels.2|实木格栅护墙板 2|kitchen|wall|100|93|3|7
        mds.wood.panels.3|实木格栅护墙板 3|kitchen|wall|100|100|1|7
        mds.wood.wall.panells.horizontal|横条木饰面墙板|kitchen|wall|144|168|3|7
        mds.wooden.panel|原木护墙板|kitchen|wall|41|181|2|7
        mds.wooden.panel.cabinet|木饰面储物柜|kitchen|floor|96|55|62|7
        mds.woodpanelsvertical|竖条实木格栅板|kitchen|wall|120|194|3|7
        """,
        // appliance · 家电 · 19 件
        """
        mds.ceiling.fan|吊扇灯|appliance|ceiling|113|22|99|7
        mds.curling.iron|卷发棒|appliance|floor|41|3|7|7
        mds.dryer|吹风机|appliance|floor|60|84|64|7
        mds.dyson.vacuum.cleaner|无线手持吸尘器|appliance|floor|28|125|26|7
        mds.fan|落地电风扇|appliance|floor|58|140|22|7
        mds.fantasy.cup|复古圣杯摆件|appliance|floor|22|14|11|7
        mds.hairdryer.1|电吹风 1|appliance|floor|14|9|34|7
        mds.hairdryer.2|电吹风 2|appliance|floor|23|9|30|7
        mds.home.theater.control|家庭影院中控器|appliance|floor|35|13|19|7
        mds.humidifier|桌面加湿器|appliance|floor|22|27|22|7
        mds.iron|蒸汽电熨斗|appliance|floor|32|15|10|7
        mds.ironing.board|折叠熨衣板|appliance|floor|168|72|41|7
        mds.little.fan|桌面迷你风扇|appliance|floor|30|40|21|7
        mds.purifier|空气净化器|appliance|floor|20|60|20|7
        mds.robot.vacuum.cleaner|智能扫地机器人|appliance|floor|45|9|45|7
        mds.traditional.folding.fan.display|和风折扇摆件|appliance|floor|64|44|7|7
        mds.tumble.dryer|滚筒烘干机|appliance|floor|111|122|38|7
        mds.vacuum.cleaner|立式吸尘器|appliance|floor|122|80|51|7
        mds.vacuum.cleaner.for.the.car|车载无线吸尘器|appliance|floor|81|97|67|7
        """,
        // machine · 机械 · 2 件
        """
        mds.chainsaw.on.wall|壁挂电锯模型|machine|wall|85|26|28|7
        mds.hand.saw.on.wall|壁挂手锯|machine|wall|16|52|3|7
        """,
        // instrument · 乐器 · 19 件
        """
        mds.cello|大提琴|instrument|wall|21|60|12|7
        mds.customvinyl|黑胶唱片封套|instrument|wall|44|43|4|7
        mds.drum.kit|架子鼓套装|instrument|floor|119|107|96|7
        mds.drum.pad|电子打击垫|instrument|floor|21|5|27|7
        mds.drum.sticks|架子鼓鼓槌|instrument|floor|4|1|3|7
        mds.guitar.amplifier|吉他音箱功放|instrument|floor|39|31|16|7
        mds.guitar.amplifier.2|吉他音箱功放|instrument|floor|56|87|33|7
        mds.guitar.amplifier.small.2|便携吉他音箱 2|instrument|floor|44|15|5|7
        mds.guitar.on.floor.1|落地吉他 1|instrument|floor|31|88|36|7
        mds.guitar.on.floor.2|落地吉他 2|instrument|floor|26|72|33|7
        mds.piano|立式钢琴|instrument|floor|126|165|175|7
        mds.shampaign.glass|香槟高脚杯|instrument|floor|4|17|4|7
        mds.shampoo|洗发水瓶|instrument|floor|8|23|8|7
        mds.sound.amplifier.new|胆机功放|instrument|floor|52|142|30|7
        mds.synth|电子合成器键盘|instrument|floor|51|3|10|7
        mds.tamper|咖啡压粉锤|instrument|floor|7|11|7|7
        mds.trumpet|小号乐器|instrument|floor|60|122|60|7
        mds.ukulele|尤克里里小吉他|instrument|wall|24|69|6|7
        mds.violin|小提琴|instrument|wall|27|75|12|7
        """,
        // prop · 摆件杂物 · 553 件
        """
        mds.a.bucket.with.fishing.rods.in.it|钓鱼竿收纳桶|prop|floor|43|144|35|7
        mds.acrion.camera|运动相机|prop|floor|13|20|12|7
        mds.air.grill|通风百叶格栅|prop|floor|31|32|36|7
        mds.alexa|智能语音音箱|prop|floor|10|4|10|7
        mds.antitheft.gate|防盗感应门|prop|floor|33|139|6|7
        mds.ar.glasses|增强现实眼镜|prop|floor|18|6|21|7
        mds.aroma.difussor|香薰扩香器|prop|floor|14|35|14|7
        mds.atm.machine|自动取款机|prop|floor|35|104|53|7
        mds.badminton.shuttle|羽毛球|prop|floor|5|5|6|7
        mds.bakery.display.2|烘焙甜品展示柜 （2）|prop|floor|67|76|43|7
        mds.balance.board|平衡训练板|prop|floor|33|20|55|7
        mds.baloons|派对气球束|prop|floor|87|146|80|7
        mds.barber.instruments|理发工具套装|prop|floor|35|20|30|7
        mds.barista.express|意式半自动咖啡机|prop|floor|49|62|48|7
        mds.base1|底座支架 1|prop|floor|29|17|17|7
        mds.base2|底座支架 2|prop|floor|36|19|30|7
        mds.base3|底座支架 3|prop|floor|25|30|30|7
        mds.base4|底座支架 4|prop|floor|21|23|25|7
        mds.base5|底座支架 5|prop|floor|22|24|25|7
        mds.battery.charger.2|电池充电器 （2）|prop|floor|30|59|36|7
        mds.bbq|户外烧烤炉|prop|floor|56|89|51|7
        mds.blotch|装饰涂鸦色块|prop|floor|25|3|25|7
        mds.board.game.custom.load|桌游棋盘套装|prop|floor|41|1|36|7
        mds.board.games.1|桌游收纳盒 1|prop|floor|19|45|12|7
        mds.board.games.2|桌游收纳盒 2|prop|floor|26|34|8|7
        mds.board.games.3|桌游收纳盒 3|prop|floor|27|10|32|7
        mds.boba.tea|珍珠奶茶|prop|floor|13|26|10|7
        mds.bone|宠物玩具骨头|prop|floor|4|3|9|7
        mds.book.opened|摊开的书本|prop|floor|33|5|23|7
        mds.book.pack.chaotic|散乱书堆|prop|floor|25|23|17|7
        mds.book.pack.horizontal|横向叠放书本|prop|floor|14|22|17|7
        mds.book1|精装书 1|prop|floor|36|24|18|7
        mds.book2|精装书 2|prop|floor|34|19|27|7
        mds.book3|精装书 3|prop|floor|36|21|18|7
        mds.book4|精装书 4|prop|floor|22|21|18|7
        mds.book5|精装书 5|prop|floor|14|21|17|7
        mds.book6|精装书 6|prop|floor|33|17|19|7
        mds.books.pack.vertical|竖排精装书组|prop|floor|20|8|24|7
        mds.boosterpedal|吉他效果器踏板|prop|floor|25|11|6|7
        mds.bowl.of.cereal|麦片碗|prop|floor|22|9|22|7
        mds.bowl.of.ramen|日式拉面碗|prop|floor|28|7|32|7
        mds.bowl1|陶瓷碗 1|prop|floor|47|8|22|7
        mds.bowl2|陶瓷碗 2|prop|floor|16|4|16|7
        mds.brush.1|画笔刷 1|prop|floor|16|1|1|7
        mds.brush.2|画笔刷 2|prop|floor|16|1|1|7
        mds.bucket|水桶|prop|floor|28|23|30|7
        mds.bucket.and.mop|拖把与水桶套装|prop|floor|61|104|34|7
        mds.bucket.with.ruffle|褶边收纳桶|prop|floor|8|34|8|7
        mds.burger|汉堡包|prop|floor|16|11|16|7
        mds.cable.organizer|理线收纳盒|prop|floor|9|2|20|7
        mds.cafe.grinder.1|商用咖啡磨豆机 1|prop|floor|26|47|22|7
        mds.cafe.machine|商用双头咖啡机|prop|floor|51|48|72|7
        mds.cake|奶油蛋糕|prop|floor|28|9|28|7
        mds.cake.display|蛋糕冷藏展示柜|prop|floor|40|78|73|7
        mds.cake.slices|切块蛋糕盘|prop|floor|27|7|27|7
        mds.calanchoe|长寿花盆栽|prop|floor|18|18|19|7
        mds.calculator|计算器|prop|floor|12|1|20|7
        mds.calendar|挂历|prop|floor|28|18|10|7
        mds.camera|相机|prop|floor|16|14|11|7
        mds.camera.tripod|相机三脚架|prop|floor|18|23|9|7
        mds.cap|棒球帽|prop|floor|23|15|30|7
        mds.cap.with.tooth.brushes|牙刷漱口杯|prop|floor|8|14|7|7
        mds.cap1|棒球帽 1|prop|floor|20|13|27|7
        mds.capsule.toy.machine.2|扭蛋机 （2）|prop|floor|54|137|54|7
        mds.cash.register|收银机|prop|floor|45|34|39|7
        mds.cash.register.1|收银机 1|prop|floor|40|25|16|7
        mds.cash.register.2|收银机 2|prop|floor|9|9|23|7
        mds.castlepc|堡垒水冷主机|prop|floor|39|65|60|7
        mds.cathouse|猫咪爬架窝|prop|floor|50|59|26|7
        mds.cezve|土耳其长柄咖啡壶|prop|floor|11|15|16|7
        mds.cezve.modern|现代长柄咖啡壶|prop|floor|7|13|18|7
        mds.charging.station|多口桌面充电站|prop|floor|17|18|25|7
        mds.charginstation|多口桌面充电站|prop|floor|44|33|33|7
        mds.cheese.balls|芝士球零食桶|prop|floor|15|23|15|7
        mds.chemex|手冲咖啡分享壶|prop|floor|10|14|10|7
        mds.child.horse|儿童木马摇椅|prop|floor|27|59|57|7
        mds.chockolate.bar|巧克力棒|prop|floor|22|2|8|7
        mds.chocolate.bar|巧克力棒|prop|floor|12|2|20|7
        mds.chopper|复古巡航摩托车|prop|floor|56|79|184|7
        mds.christmas.hat|圣诞帽|prop|floor|26|23|40|7
        mds.christmasdecor1|圣诞摆件 1|prop|floor|22|4|8|7
        mds.christmasdecor2|圣诞摆件 2|prop|wall|37|38|1|7
        mds.christmasdecor4|圣诞摆件 4|prop|floor|42|57|12|7
        mds.christmasdecor5|圣诞摆件 5|prop|wall|31|32|18|7
        mds.christmasdecor6|圣诞摆件 6|prop|floor|51|90|70|7
        mds.christmasdecor7|圣诞摆件 7|prop|floor|17|36|18|7
        mds.claw.machine.2|抓娃娃机 （2）|prop|floor|54|151|72|7
        mds.cleaning.liquid.1|清洁喷雾瓶 1|prop|floor|24|35|10|7
        mds.cleaning.liquid.2|清洁喷雾瓶 2|prop|floor|16|32|8|7
        mds.cleaning.liquid.3|清洁喷雾瓶 3|prop|floor|10|28|5|7
        mds.cleaning.mop|平板拖把|prop|floor|23|3|22|7
        mds.coaster|杯垫|prop|floor|14|2|14|7
        mds.coaster.holder.2|杯垫收纳架 （2）|prop|floor|15|15|15|7
        mds.coaster.square|方形隔热杯垫|prop|floor|12|1|12|7
        mds.cockpit|模拟赛车驾驶舱|prop|floor|192|88|137|7
        mds.cold.latte|冰拿铁咖啡杯|prop|floor|11|23|11|7
        mds.comod.1.2|多斗抽屉柜 1 （2）|prop|floor|121|81|46|7
        mds.comod.2|多斗抽屉柜 2|prop|floor|121|82|46|7
        mds.cone|路锥摆件|prop|floor|60|60|60|7
        mds.cookies|曲奇饼干|prop|floor|24|5|18|7
        mds.cosmetic.kit|化妆品收纳盒|prop|floor|25|19|16|7
        mds.coushion|软垫抱枕|prop|floor|30|15|62|7
        mds.croissant|牛角可颂面包|prop|floor|28|9|28|7
        mds.crossover|龙门架训练器|prop|floor|272|182|58|7
        mds.cube|几何方块的摆件|prop|floor|60|60|60|7
        mds.cue.board|台球杆挂架|prop|floor|44|131|18|7
        mds.cup.1|马克杯 1|prop|floor|13|7|11|7
        mds.cup.2|马克杯 2|prop|floor|22|8|22|7
        mds.cup.with.custom.image|印花马克杯|prop|floor|12|9|9|7
        mds.cup.with.water|透明水杯|prop|floor|7|14|7|7
        mds.custom|定制装饰件|prop|floor|25|3|25|7
        mds.custom.cdordvd|光盘收纳盒|prop|floor|17|2|24|7
        mds.cylinder|圆柱摆件|prop|floor|60|60|60|7
        mds.cylinder.lowpoly|几何圆柱摆件|prop|floor|60|60|60|7
        mds.dac|桌面音频解码器|prop|floor|26|5|11|7
        mds.dakimakura|等身长抱枕|prop|floor|33|13|100|7
        mds.deck|专业滑板|prop|floor|7|30|27|7
        mds.decor1|桌面摆件 1|prop|floor|7|13|7|7
        mds.decor10|桌面摆件 10|prop|floor|7|17|8|7
        mds.decor11|桌面摆件 11|prop|floor|22|1|15|7
        mds.decor12|桌面摆件 12|prop|floor|7|7|7|7
        mds.decor2|桌面摆件 2|prop|floor|21|7|12|7
        mds.decor3|桌面摆件 3|prop|floor|20|13|22|7
        mds.decor4|桌面摆件 4|prop|floor|23|10|14|7
        mds.decor5|桌面摆件 5|prop|floor|8|9|11|7
        mds.decor6|桌面摆件 6|prop|floor|7|17|8|7
        mds.decor7|桌面摆件 7|prop|floor|7|17|8|7
        mds.decor8|桌面摆件 8|prop|floor|7|17|8|7
        mds.decor9|桌面摆件 9|prop|floor|7|17|8|7
        mds.deep.plate|深口汤盘|prop|floor|28|8|28|7
        mds.defaultpumkin|万圣节南瓜摆件|prop|floor|41|36|41|7
        mds.deodorant|香体喷雾|prop|floor|6|12|3|7
        mds.dice.pack.1|多面体骰子组 1|prop|floor|11|3|4|7
        mds.dino.plush|小恐龙毛绒公仔|prop|floor|16|41|37|7
        mds.dispenser|按压皂液器|prop|floor|11|16|20|7
        mds.disposable.cup|外带纸杯|prop|floor|8|12|8|7
        mds.dj.controller.1.2|打碟混音控制器 1 2|prop|floor|46|8|32|7
        mds.dj.controller.2|打碟混音控制器 2|prop|floor|48|8|27|7
        mds.dnd.board|奇幻跑团地图板|prop|floor|50|2|50|7
        mds.donut|甜甜圈|prop|floor|14|6|14|7
        mds.donuts.tray|甜甜圈托盘|prop|floor|30|7|10|7
        mds.dotted.dice|点数骰子摆件|prop|floor|8|4|9|7
        mds.drinks.firdge.tall|立式冷饮展示柜|prop|floor|32|103|26|7
        mds.drone1|四轴无人机 1|prop|floor|46|10|46|7
        mds.drone2|四轴无人机 2|prop|floor|50|18|53|7
        mds.drpiping.2|外露工业管道 （2）|prop|floor|25|40|25|7
        mds.duck|小黄鸭摆件|prop|floor|6|9|11|7
        mds.duct.tape|强力胶带卷|prop|floor|12|5|12|7
        mds.dumbel|健身哑铃|prop|floor|27|35|23|7
        mds.earphones|入耳式耳机|prop|floor|13|1|14|7
        mds.egg.pack|鸡蛋收纳盒|prop|floor|25|6|10|7
        mds.eiling.plinth.1.out|外角石膏顶角线|prop|floor|10|10|10|7
        mds.eiling.plinth.2.out|双层外角顶角线|prop|floor|12|12|12|7
        mds.elctric.screw.driver|电动螺丝刀|prop|floor|7|21|22|7
        mds.electric.toothbrush|电动牙刷|prop|floor|3|11|3|7
        mds.electronics.1|电子套件 1|prop|floor|10|3|21|7
        mds.electronics.2|电子套件 2|prop|floor|8|1|12|7
        mds.electronics.3|电子套件 3|prop|floor|14|1|10|7
        mds.electronics.4|电子套件 4|prop|floor|23|3|3|7
        mds.eraser|橡皮擦|prop|floor|8|2|4|7
        mds.espresso.glass|浓缩咖啡玻璃杯|prop|floor|9|9|9|7
        mds.espresso.glass.full|满杯浓缩咖啡|prop|floor|9|9|9|7
        mds.f1.steering.wheel.fixed|方程式赛车方向盘|prop|floor|35|21|29|7
        mds.f15|字母灯饰 15|prop|floor|130|72|317|7
        mds.f150|字母灯饰 150|prop|floor|138|125|350|7
        mds.fabric.swatch|布料色卡挂板|prop|floor|21|1|31|7
        mds.facepumkin.2|笑脸南瓜灯 （2）|prop|floor|41|38|41|7
        mds.facepumkin2|笑脸南瓜灯 2|prop|floor|41|48|41|7
        mds.facepumkin3|笑脸南瓜灯 3|prop|floor|41|36|41|7
        mds.film.reels|复古胶片盘|prop|floor|60|12|41|7
        mds.fire.extinguisher|壁挂灭火器|prop|floor|20|43|11|7
        mds.fireplace|壁炉|prop|floor|118|87|74|7
        mds.fish1|观赏鱼摆件 1|prop|floor|2|7|13|7
        mds.fish2|观赏鱼摆件 2|prop|floor|1|8|10|7
        mds.fish3|观赏鱼摆件 3|prop|floor|2|7|13|7
        mds.fish4|观赏鱼摆件 4|prop|floor|2|7|13|7
        mds.fish5|观赏鱼摆件 5|prop|floor|1|8|10|7
        mds.fishtank1|玻璃鱼缸 1|prop|floor|19|14|19|7
        mds.fishtank2|玻璃鱼缸 2|prop|floor|41|28|21|7
        mds.fishtank3|玻璃鱼缸 3|prop|floor|35|46|40|7
        mds.fix7|固定挂件 7|prop|floor|10|21|15|7
        mds.fix8|固定挂件 8|prop|floor|79|53|116|7
        mds.flash.drive|优盘闪存盘|prop|floor|8|1|3|7
        mds.flip.flops|沙滩人字拖|prop|floor|33|5|38|7
        mds.fluffy.hand.rest|毛绒键盘手托|prop|floor|48|2|12|7
        mds.flybase1|飞行摇杆底座 1|prop|floor|28|14|39|7
        mds.flybase2|飞行摇杆底座 2|prop|floor|38|15|38|7
        mds.fodder1|宠物粮袋 1|prop|floor|11|27|22|7
        mds.fodder2|宠物粮袋 2|prop|floor|24|48|36|7
        mds.football|足球|prop|floor|24|24|24|7
        mds.football.boots|足球战靴|prop|floor|19|12|25|7
        mds.footrest|脚踏凳|prop|floor|41|14|34|7
        mds.fork|餐叉|prop|floor|2|1|19|7
        mds.french.fries|炸薯条盒|prop|floor|29|4|29|7
        mds.french.press|法压咖啡壶|prop|floor|14|25|21|7
        mds.frodge.tall.double|对开门大冰箱|prop|floor|88|194|64|7
        mds.fruit.bowl|水果果盘|prop|floor|29|9|29|7
        mds.fruits.vegs.display.2|果蔬超市货架 （2）|prop|floor|125|114|61|7
        mds.fuel.barrel|工业油桶|prop|floor|40|59|40|7
        mds.fullrig1|全套模拟驾驶舱 1|prop|floor|144|113|166|7
        mds.fullrig2|全套模拟驾驶舱 2|prop|floor|91|120|121|7
        mds.game.catriges|复古游戏卡带|prop|floor|18|17|13|7
        mds.game1|游戏盒 1|prop|floor|34|27|27|7
        mds.game2|游戏盒 2|prop|floor|5|13|25|7
        mds.game3|游戏盒 3|prop|floor|31|15|21|7
        mds.gear.shifter|模拟赛车排挡杆|prop|floor|19|19|25|7
        mds.generator|便携发电机|prop|floor|41|42|64|7
        mds.ghost.staying.2|幽灵立式摆件 （2）|prop|floor|105|110|115|7
        mds.gingerbread.man|姜饼人公仔|prop|floor|17|2|21|7
        mds.glass|玻璃水杯|prop|floor|7|18|7|7
        mds.glass.of.vine|高脚红酒杯|prop|floor|7|18|7|7
        mds.glass.with.drink.and.ice.cubes|加冰冷饮玻璃杯|prop|floor|10|17|10|7
        mds.gloves|防护手套|prop|floor|28|4|24|7
        mds.glue.gun|热熔胶枪|prop|floor|25|5|19|7
        mds.glue.stick|固体胶棒|prop|floor|1|1|21|7
        mds.goxlr|直播声卡调音台|prop|floor|27|7|20|7
        mds.grill|烤肉架|prop|floor|36|34|26|7
        mds.gtr|跑车模型|prop|floor|125|92|308|7
        mds.gum|口香糖|prop|floor|19|4|12|7
        mds.gummies|水果软糖|prop|floor|8|27|23|7
        mds.gymmachine1|综合力量训练器 1|prop|floor|80|130|71|7
        mds.gymmachine2|综合力量训练器 2|prop|floor|129|169|104|7
        mds.gymmachine3|综合力量训练器 3|prop|floor|93|180|79|7
        mds.hair.brush.1|气垫梳子 1|prop|floor|7|1|19|7
        mds.hair.brush.2|气垫梳子 2|prop|floor|20|6|5|7
        mds.hair.machine.1|理发电推剪 1|prop|floor|7|13|3|7
        mds.ham|火腿|prop|floor|8|8|15|7
        mds.hamster|仓鼠笼|prop|floor|42|13|26|7
        mds.hand.grinder.1|手摇咖啡磨豆机 1|prop|floor|16|26|16|7
        mds.hand.watch|机械腕表|prop|floor|12|6|9|7
        mds.handbrake1|赛车手刹杆 1|prop|floor|17|39|7|7
        mds.handbrake2|赛车手刹杆 2|prop|floor|6|48|15|7
        mds.handbreak.for.racing.sim|模拟赛车液压手刹|prop|floor|18|36|7|7
        mds.handgrinder2|手摇咖啡磨豆机 2|prop|floor|10|21|15|7
        mds.hanging.cups|悬挂马克杯架|prop|wall|55|15|10|7
        mds.helmet|头盔|prop|floor|18|13|28|7
        mds.hobby1|手工艺工具组 1|prop|floor|185|132|79|7
        mds.hobby10|手工艺工具组 10|prop|floor|107|2|107|7
        mds.hobby11|手工艺工具组 11|prop|floor|36|46|158|7
        mds.hobby12|手工艺工具组 12|prop|floor|107|2|107|7
        mds.hobby13|手工艺工具组 13|prop|floor|237|60|139|7
        mds.hobby14|手工艺工具组 14|prop|floor|83|193|65|7
        mds.hobby15|手工艺工具组 15|prop|floor|72|150|122|7
        mds.hobby16|手工艺工具组 16|prop|floor|68|190|61|7
        mds.hobby17|手工艺工具组 17|prop|floor|23|181|97|7
        mds.hobby18|手工艺工具组 18|prop|floor|176|195|155|7
        mds.hobby19|手工艺工具组 19|prop|floor|84|195|76|7
        mds.hobby2|手工艺工具组 2|prop|floor|94|100|46|7
        mds.hobby20|手工艺工具组 20|prop|floor|91|190|105|7
        mds.hobby21|手工艺工具组 21|prop|floor|72|176|54|7
        mds.hobby22|手工艺工具组 22|prop|floor|148|135|206|7
        mds.hobby23|手工艺工具组 23|prop|floor|51|190|85|7
        mds.hobby24|手工艺工具组 24|prop|floor|18|7|19|7
        mds.hobby25|手工艺工具组 25|prop|floor|18|9|19|7
        mds.hobby26|手工艺工具组 26|prop|floor|31|123|31|7
        mds.hobby27|手工艺工具组 27|prop|floor|23|23|15|7
        mds.hobby28|手工艺工具组 28|prop|floor|50|18|45|7
        mds.hobby29|手工艺工具组 29|prop|floor|14|10|16|7
        mds.hobby3|手工艺工具组 3|prop|floor|85|11|19|7
        mds.hobby43|手工艺工具组 43|prop|floor|128|137|266|7
        mds.hobby44|手工艺工具组 44|prop|floor|31|101|125|7
        mds.hobby45|手工艺工具组 45|prop|floor|34|100|22|7
        mds.hobby46|手工艺工具组 46|prop|floor|34|72|102|7
        mds.hobby47|手工艺工具组 47|prop|floor|33|62|32|7
        mds.hobby48|手工艺工具组 48|prop|floor|20|38|19|7
        mds.hobby49|手工艺工具组 49|prop|floor|44|46|41|7
        mds.hobby5|手工艺工具组 5|prop|floor|58|44|142|7
        mds.hobby50|手工艺工具组 50|prop|floor|36|53|32|7
        mds.hobby52|手工艺工具组 52|prop|floor|119|117|204|7
        mds.hobby55|手工艺工具组 55|prop|floor|34|100|22|7
        mds.hobby57|手工艺工具组 57|prop|floor|40|119|27|7
        mds.hobby58|手工艺工具组 58|prop|floor|32|43|35|7
        mds.hobby6|手工艺工具组 6|prop|floor|145|96|127|7
        mds.hobby60|手工艺工具组 60|prop|floor|38|39|51|7
        mds.hobby61|手工艺工具组 61|prop|floor|12|24|13|7
        mds.hobby7|手工艺工具组 7|prop|floor|23|23|40|7
        mds.hobby8|手工艺工具组 8|prop|floor|23|23|40|7
        mds.hobby9|手工艺工具组 9|prop|floor|77|4|147|7
        mds.hourglass|计时沙漏|prop|floor|12|23|12|7
        mds.hyte.y70|海景房斜角机箱 70|prop|floor|32|45|47|7
        mds.ice.cream.bowl|冰淇淋甜品碗|prop|floor|18|13|18|7
        mds.ice.cream.freezer|冰淇淋冷柜|prop|floor|119|76|70|7
        mds.ikea.alex|经典多斗文件柜|prop|floor|39|66|52|7
        mds.irrigator|冲牙器|prop|floor|26|32|18|7
        mds.jenga|层层叠积木|prop|floor|25|26|15|7
        mds.jewelry.display.case|珠宝玻璃展柜|prop|floor|132|76|49|7
        mds.jordans.no.logo|高帮潮流球鞋|prop|floor|34|21|30|7
        mds.jump.rope|健身跳绳|prop|floor|35|5|33|7
        mds.keys|钥匙串|prop|floor|9|1|7|7
        mds.kitchen.island.1|厨房中岛台 1|prop|floor|179|72|90|7
        mds.kitchen.island.2|厨房中岛台 2|prop|floor|180|71|90|7
        mds.knife|厨师刀|prop|floor|26|1|2|7
        mds.knifes.pack.placed|刀座刀具套装|prop|floor|9|30|12|7
        mds.koen|现代布艺单椅|prop|floor|144|81|326|7
        mds.ladder|折叠梯|prop|floor|57|144|91|7
        mds.land|绿植景观盆|prop|floor|130|118|317|7
        mds.large.enter.pilllow|超大回车键减压枕|prop|floor|21|14|28|7
        mds.latte|拿铁咖啡|prop|floor|14|11|19|7
        mds.latte.1|拿铁咖啡 1|prop|floor|14|11|19|7
        mds.lawnmower|割草机|prop|floor|35|82|91|7
        mds.leash1|宠物牵引绳 1|prop|floor|16|2|10|7
        mds.leash2|宠物牵引绳 2|prop|floor|16|3|25|7
        mds.leg.press|倒蹬腿部训练机|prop|floor|111|123|184|7
        mds.lego|拼搭积木|prop|floor|5|1|3|7
        mds.loofah.1|沐浴球 1|prop|floor|18|15|19|7
        mds.loofah.2|沐浴球 2|prop|floor|10|4|15|7
        mds.magazines|时尚杂志册|prop|floor|40|3|21|7
        mds.mannequin|服装人体模特|prop|floor|31|128|29|7
        mds.marbleplate|大理石托盘|prop|wall|100|50|1|7
        mds.marbleplate.clone|大理石纹浅盘|prop|wall|100|50|1|7
        mds.marker|白板马克笔|prop|floor|18|2|2|7
        mds.markers.pack.horizontal.2|横排马克笔套装 （2）|prop|floor|19|32|14|7
        mds.mds|梦想桌面灯牌|prop|floor|25|3|25|7
        mds.medal|荣誉奖牌|prop|floor|17|1|37|7
        mds.metal.shelving.unit|多层金属置物架|prop|floor|91|134|34|7
        mds.microscope|光学显微镜|prop|floor|13|32|17|7
        mds.milk.big.package|大盒纯牛奶|prop|floor|10|26|7|7
        mds.milk.jug|拉花奶缸|prop|floor|12|12|14|7
        mds.milk.package|盒装牛奶|prop|floor|11|17|6|7
        mds.mini.arcade.machine.fixed|桌面迷你街机|prop|floor|48|66|45|7
        mds.mini.calendar|桌面迷你台历|prop|floor|13|15|15|7
        mds.mini.ladder|迷你装饰木梯|prop|floor|126|105|79|7
        mds.mini.pc|迷你主机|prop|floor|11|14|14|7
        mds.minifigure.1|潮玩公仔摆件 1|prop|floor|11|20|10|7
        mds.minifigure.2|潮玩公仔摆件 2|prop|floor|11|18|8|7
        mds.minifigure.3|潮玩公仔摆件 3|prop|floor|11|19|9|7
        mds.minifigure.4.2|潮玩公仔摆件 4 （2）|prop|floor|12|19|11|7
        mds.minifigure.5.2|潮玩公仔摆件 5 （2）|prop|floor|13|20|12|7
        mds.mixer|厨师搅拌机|prop|floor|24|9|34|7
        mds.mobile.order.pick.up|手机点餐取餐牌|prop|floor|70|103|34|7
        mds.model.boat.new|帆船模型摆件|prop|floor|34|13|11|7
        mds.model.sailboat|古典帆船模型|prop|floor|38|48|13|7
        mds.model.train|复古火车模型|prop|floor|10|14|50|7
        mds.modern.cafe.machine|现代智能咖啡机|prop|floor|79|53|117|7
        mds.modern.hand.grinder|现代手摇磨豆机|prop|floor|7|22|21|7
        mds.monkey.plushy|小猴子毛绒玩偶|prop|floor|47|39|39|7
        mds.motionrig1|六轴动感模拟座舱 1|prop|floor|55|78|117|7
        mds.motionrig2|六轴动感模拟座舱 2|prop|floor|90|77|77|7
        mds.motionrig3|六轴动感模拟座舱 3|prop|floor|131|69|80|7
        mds.motionsensor|人体红外传感器|prop|floor|11|13|19|7
        mds.muffin|纸杯松饼|prop|floor|8|5|8|7
        mds.music|音符霓虹灯|prop|floor|8|20|19|7
        mds.music2|音符霓虹灯 2|prop|floor|7|19|7|7
        mds.music3|音符霓虹灯 3|prop|floor|58|43|14|7
        mds.napkin.holder|餐巾纸巾架|prop|floor|21|16|13|7
        mds.network.filter|防浪涌排插电源|prop|floor|19|26|19|7
        mds.noodles|桶装方便面|prop|floor|21|12|22|7
        mds.note.book|硬壳笔记本|prop|floor|29|4|22|7
        mds.notepad|便签本|prop|floor|22|3|26|7
        mds.numpad|无线数字小键盘|prop|floor|9|3|14|7
        mds.old.camera|复古胶片相机|prop|floor|14|12|15|7
        mds.one.book.horizontal|平放单本图书|prop|floor|21|4|30|7
        mds.one.book.vertical|立放单本图书|prop|floor|21|30|4|7
        mds.open.sign|营业中灯牌|prop|floor|1|19|42|7
        mds.other1|杂物摆件 1|prop|floor|17|31|16|7
        mds.packagerush|快递包裹堆|prop|floor|25|3|25|7
        mds.paint|颜料桶|prop|floor|11|30|11|7
        mds.paint.tube|油画颜料管|prop|floor|16|4|4|7
        mds.pair.of.glasses|平光镜框|prop|floor|22|5|9|7
        mds.pair.of.glasses.2|平光镜框 2|prop|floor|21|2|8|7
        mds.pallet|木托盘|prop|floor|77|17|77|7
        mds.pallet.jack|手动液压搬运车|prop|floor|45|94|118|7
        mds.pallete|美术调色板|prop|floor|37|2|36|7
        mds.paper.holder.with.ruffle.2|木质卷纸架 （2）|prop|floor|26|74|15|7
        mds.parfume.organizer|香水展示托盘|prop|floor|34|29|31|7
        mds.parrot1|鹦鹉栖架 1|prop|floor|26|31|20|7
        mds.parrot2|鹦鹉栖架 2|prop|floor|54|144|54|7
        mds.pc1|台式电脑主机 1|prop|floor|52|53|24|7
        mds.pc2|台式电脑主机 2|prop|floor|49|44|26|7
        mds.pc3|台式电脑主机 3|prop|floor|21|39|44|7
        mds.pc4|台式电脑主机 4|prop|floor|54|52|21|7
        mds.pc5|台式电脑主机 5|prop|floor|60|55|27|7
        mds.pedals1|脚踏板 1|prop|floor|36|32|32|7
        mds.pedals2|脚踏板 2|prop|floor|38|23|30|7
        mds.pedals3|脚踏板 3|prop|floor|31|25|36|7
        mds.pedals4|脚踏板 4|prop|floor|44|43|40|7
        mds.pen|钢笔|prop|floor|17|1|2|7
        mds.pencil|铅笔|prop|floor|16|1|1|7
        mds.pharmacy|医药急救箱|prop|floor|36|26|19|7
        mds.pharmacy.display|药妆展示架|prop|floor|100|182|38|7
        mds.phone|智能手机|prop|floor|8|1|17|7
        mds.phone.camera.upwards|仰拍手机支架|prop|floor|9|1|20|7
        mds.phone.charger.1|手机充电器 1|prop|floor|12|3|15|7
        mds.phone.charger.2|手机充电器 2|prop|floor|16|4|9|7
        mds.pie|苹果派|prop|floor|26|4|26|7
        mds.pizza|意式披萨|prop|floor|32|2|32|7
        mds.plastic.tray|长方形托盘|prop|floor|32|13|32|7
        mds.plate|陶瓷餐盘|prop|floor|28|2|28|7
        mds.platform|展示地台|prop|floor|24|1|35|7
        mds.plazmaball|静电离子魔球|prop|floor|19|28|18|7
        mds.plinth.1|踢脚线 1|prop|floor|1|5|50|7
        mds.plinth.2|踢脚线 2|prop|floor|1|4|82|7
        mds.plinth.3.out|外转角踢脚线|prop|floor|2|5|2|7
        mds.plinth.4|踢脚线 4|prop|floor|1|5|50|7
        mds.plushy.1|毛绒公仔 1|prop|floor|23|28|18|7
        mds.plushy.2|毛绒公仔 2|prop|floor|37|50|43|7
        mds.plushy.3|毛绒公仔 3|prop|floor|21|14|57|7
        mds.plushy.4|毛绒公仔 4|prop|floor|35|35|23|7
        mds.plushy.5|毛绒公仔 5|prop|floor|31|43|42|7
        mds.popcorn.machine|复古爆米花机|prop|floor|53|68|53|7
        mds.portafilter|咖啡机冲煮手柄|prop|floor|8|6|21|7
        mds.pos|刷卡收银终端|prop|floor|44|37|30|7
        mds.present.1|礼品盒 1|prop|floor|21|12|21|7
        mds.present.2|礼品盒 2|prop|floor|36|39|36|7
        mds.prop1|装饰小件 1|prop|floor|26|31|9|7
        mds.prop2|装饰小件 2|prop|floor|24|11|15|7
        mds.prop3|装饰小件 3|prop|floor|10|10|10|7
        mds.ps.4|游戏主机 4|prop|floor|28|5|27|7
        mds.ps.5.on.side|卧式次世代游戏主机|prop|floor|43|10|29|7
        mds.ps.disks|游戏光盘盒|prop|floor|24|8|26|7
        mds.puller|拔键器|prop|floor|17|2|17|7
        mds.pumkinwithhat.3|戴巫师帽南瓜 （3）|prop|floor|41|49|41|7
        mds.queue.barrier.posts|排队隔离一米线|prop|floor|74|83|15|7
        mds.racing.pedals|赛车金属脚踏板|prop|floor|43|17|31|7
        mds.racing.rig.1|专业赛车模拟器架 1|prop|floor|183|104|166|7
        mds.racing.rig.2|专业赛车模拟器架 2|prop|floor|61|110|155|7
        mds.racing.wheel|力反馈赛车方向盘|prop|floor|29|35|37|7
        mds.racingdash1|赛车数字仪表盘 1|prop|floor|5|10|12|7
        mds.racingdash2|赛车数字仪表盘 2|prop|floor|12|11|7|7
        mds.racingshoes|赛车驾驶靴|prop|floor|36|16|36|7
        mds.radiator.3|暖气片 3|prop|floor|78|51|22|7
        mds.radiofix|复古收音机|prop|floor|29|22|14|7
        mds.raspberry.pi|树莓派开发板|prop|floor|15|2|8|7
        mds.raven|乌鸦摆件|prop|floor|12|13|36|7
        mds.razer|电竞外设礼盒|prop|floor|20|6|22|7
        mds.record.player.1.fixed|木纹黑胶唱片机|prop|floor|38|38|37|7
        mds.record.player.2.fixed|现代黑胶唱片机|prop|floor|45|74|57|7
        mds.recordplayer|复古黑胶唱机|prop|floor|47|38|42|7
        mds.refrigerated.display.case.2|商用冷链展示柜 （2）|prop|floor|117|106|56|7
        mds.rig1|外设支架 1|prop|floor|74|123|87|7
        mds.rig2|外设支架 2|prop|floor|153|106|59|7
        mds.rig3|外设支架 3|prop|floor|129|127|58|7
        mds.rig4|外设支架 4|prop|floor|102|99|58|7
        mds.rig5|外设支架 5|prop|floor|95|82|73|7
        mds.rig6|外设支架 6|prop|floor|133|109|166|7
        mds.robot|智能机器人摆件|prop|floor|11|19|9|7
        mds.rocket.model|航天火箭模型|prop|floor|16|13|22|7
        mds.rockpccase|凌厉棱角机箱|prop|floor|43|66|56|7
        mds.room.devider.1|折叠屏风隔断 1|prop|floor|183|196|2|7
        mds.room.devider.2|折叠屏风隔断 2|prop|floor|116|180|3|7
        mds.rope|健身战绳|prop|floor|40|5|8|7
        mds.rose|永生花玫瑰|prop|floor|25|3|25|7
        mds.rubick.cube.1.copy|竞速三阶魔方|prop|floor|9|9|9|7
        mds.rubick.cube.2|三阶魔方 2|prop|floor|13|12|15|7
        mds.rubick.cube.3.copy|异形魔方摆件|prop|floor|9|9|9|7
        mds.rucksack|双肩背包|prop|floor|33|45|29|7
        mds.ruller|直尺|prop|floor|22|1|3|7
        mds.sandwich|三明治|prop|floor|15|5|18|7
        mds.santa.small.figure.4|圣诞老人公仔 （4）|prop|floor|25|30|9|7
        mds.scissors|剪刀|prop|floor|10|1|16|7
        mds.scratchingpost1|剑麻猫抓柱 1|prop|floor|47|20|21|7
        mds.scratchingpost2|剑麻猫抓柱 2|prop|floor|22|37|22|7
        mds.self.checkout.machine|自助结账收银机|prop|floor|148|185|46|7
        mds.sewing.machine|家用缝纫机|prop|floor|44|34|17|7
        mds.shawarma.1|烤肉卷饼机 1|prop|floor|27|10|27|7
        mds.shifter1|排挡杆 1|prop|floor|12|24|16|7
        mds.shifter2|排挡杆 2|prop|floor|14|28|12|7
        mds.shoes.1|休闲鞋 1|prop|floor|35|30|40|7
        mds.shoes2|休闲鞋 2|prop|floor|25|24|25|7
        mds.simple.espresso.machine|家用意式咖啡机|prop|floor|32|52|42|7
        mds.sketchbook|素描速写本|prop|floor|22|2|31|7
        mds.slippers|居家拖鞋|prop|floor|41|10|40|7
        mds.slushy.machine.2|冰沙冷饮机 （2）|prop|floor|20|83|49|7
        mds.small.safe|小型密码保险箱|prop|floor|46|35|38|7
        mds.smile|笑脸霓虹灯|prop|floor|25|3|25|7
        mds.smith|史密斯训练架|prop|floor|139|175|184|7
        mds.snack|袋装零食|prop|floor|8|29|23|7
        mds.snacks.1|零食大礼包 1|prop|floor|28|12|28|7
        mds.snacks.2|零食大礼包 2|prop|floor|20|25|20|7
        mds.snacks.3|零食大礼包 3|prop|floor|30|12|30|7
        mds.sneakers.1|运动球鞋 1|prop|floor|43|19|45|7
        mds.sneakers.2|运动球鞋 2|prop|floor|37|12|41|7
        mds.snowglobe|飘雪水晶球|prop|floor|24|27|24|7
        mds.snowman.small.figure|小雪人摆件|prop|floor|15|33|21|7
        mds.sound.recording.mic.1|录音室电容麦克风 1|prop|floor|31|126|34|7
        mds.sound.recording.mic.2|录音室电容麦克风 2|prop|floor|21|122|19|7
        mds.soundbar|回音壁条形音箱|prop|floor|80|5|9|7
        mds.speedcubers.timer|魔方竞速计时器|prop|floor|40|3|11|7
        mds.spool.of.thread|缝纫线轴|prop|floor|7|10|7|7
        mds.spoon|餐勺|prop|floor|5|1|20|7
        mds.stack.of.plates|叠放餐盘组|prop|floor|28|7|28|7
        mds.staying.skeleton|万圣节骷髅模型|prop|floor|59|146|35|7
        mds.steel.pipe.2|工业钢管 （2）|prop|floor|200|21|21|7
        mds.steel.pipe.corner.2|钢管转角弯头 2|prop|floor|111|21|110|7
        mds.stepladder|人字折叠梯|prop|floor|91|136|48|7
        mds.streamdeck.2|直播中控按键台 2|prop|floor|10|8|8|7
        mds.streamer.cam|高清直播摄像头|prop|floor|23|30|27|7
        mds.streamer.cam.2|高清直播摄像头 2|prop|floor|13|42|10|7
        mds.suitcase.1|旅行拉杆箱 1|prop|floor|47|82|25|7
        mds.suitcase.2|旅行拉杆箱 2|prop|floor|40|84|20|7
        mds.sun.hat|宽檐遮阳草帽|prop|floor|24|12|24|7
        mds.supra|传奇跑车模型|prop|floor|136|94|339|7
        mds.sushi.piala|日式寿司蘸料碟|prop|floor|9|2|9|7
        mds.sushi.set|寿司木船拼盘|prop|floor|25|4|16|7
        mds.sushi.stiks|日式竹筷|prop|floor|9|2|31|7
        mds.syrup.botle|风味糖浆瓶|prop|floor|6|25|6|7
        mds.tape.recorder|复古盘式录音机|prop|floor|50|37|12|7
        mds.tatami|日式榻榻米地垫|prop|floor|90|3|142|7
        mds.tea.cup|陶瓷品茗杯|prop|floor|13|23|9|7
        mds.tea.set|功夫茶具套装|prop|floor|60|17|60|7
        mds.tennisball|网球|prop|floor|7|7|7|7
        mds.thermos|保温杯|prop|floor|11|27|9|7
        mds.timer|厨房计时器|prop|floor|22|7|11|7
        mds.toothpaste|牙膏|prop|floor|14|3|3|7
        mds.tower.pc|全塔式电脑主机|prop|floor|39|59|22|7
        mds.toy.robot|发条玩具机器人|prop|floor|23|35|7|7
        mds.trapezoid|梯形奇光板|prop|floor|120|60|60|7
        mds.tray|收纳托盘|prop|floor|39|2|39|7
        mds.trimmer|电动理发器|prop|floor|16|4|4|7
        mds.trophy|冠军奖杯|prop|floor|16|49|24|7
        mds.tube.1|装饰圆管 1|prop|floor|4|18|4|7
        mds.tube.2|装饰圆管 2|prop|floor|8|20|8|7
        mds.tube.3|装饰圆管 3|prop|floor|7|16|5|7
        mds.tube.4|装饰圆管 4|prop|floor|12|10|12|7
        mds.tube.5|装饰圆管 5|prop|floor|8|23|8|7
        mds.typewriter|复古打字机|prop|floor|41|20|43|7
        mds.umbrella.holder|雨伞收纳桶|prop|floor|36|80|13|7
        mds.usb.hub|扩展坞分线器|prop|floor|10|4|9|7
        mds.usb.hub.vertical|立式扩展坞|prop|floor|8|18|15|7
        mds.usbhub|扩展坞分线器|prop|floor|7|2|24|7
        mds.vase.1|艺术花瓶 1|prop|floor|40|20|40|7
        mds.vase.2|艺术花瓶 2|prop|floor|26|29|26|7
        mds.vase.with.fruits|高脚水果花瓶|prop|floor|28|23|28|7
        mds.vase1|艺术花瓶 1|prop|floor|17|30|17|7
        mds.vase2|艺术花瓶 2|prop|floor|13|23|13|7
        mds.vase3|艺术花瓶 3|prop|floor|23|30|23|7
        mds.vending.corner|自助售货角|prop|floor|77|167|77|7
        mds.vending.machine|综合自动售货机|prop|floor|72|146|59|7
        mds.vertical.disks|立式光盘架|prop|floor|9|23|16|7
        mds.vhs.tape|复古录像带|prop|floor|23|3|13|7
        mds.video.camera|专业摄像机|prop|floor|36|21|21|7
        mds.vitamins|维生素保健瓶|prop|floor|8|14|8|7
        mds.vr.controllers|虚拟现实体感手柄|prop|floor|27|9|13|7
        mds.vr.helmet|虚拟现实头显|prop|floor|21|19|28|7
        mds.waffle|华夫饼|prop|floor|9|1|9|7
        mds.waffle.maker|华夫饼烤盘机|prop|floor|25|32|30|7
        mds.walkman|复古随身听|prop|floor|20|25|22|7
        mds.washing.machine.2|滚筒洗衣机 2|prop|floor|55|77|67|7
        mds.washing.machine.3|滚筒洗衣机 （3）|prop|floor|60|84|60|7
        mds.watchcase|腕表收藏盒|prop|floor|30|19|17|7
        mds.water.big|大桶矿泉水|prop|floor|20|47|20|7
        mds.water.dispenser.1|立式饮水机 1|prop|floor|33|137|37|7
        mds.web.cam|网络摄像头|prop|floor|14|12|10|7
        mds.welding.mask|电焊防护面罩|prop|floor|30|26|43|7
        mds.wheel.horizontal|平放赛车轮毂|prop|floor|51|17|51|7
        mds.wheel.vertical|立放跑车轮胎|prop|floor|51|51|17|7
        mds.witchhat|万圣节巫师帽|prop|floor|53|31|53|7
        mds.wooden.display.360|实木多层展示台 360|prop|floor|48|110|123|7
        mds.wooden.display.360.2|实木多层展示台 360 2|prop|floor|85|104|84|7
        mds.yarn.ball|毛线团|prop|floor|11|7|8|7
        mds.zengarden1|枯山水微景观盘 1|prop|floor|53|24|53|7
        mds.zengarden2|枯山水微景观盘 2|prop|floor|38|13|23|7
        mds.zengarden3|枯山水微景观盘 3|prop|floor|49|19|49|7
        """,
        // storage · 收纳 · 99 件
        """
        mds.aroma.candle|香薰蜡烛|storage|floor|17|10|11|7
        mds.bag.1|手提包 1|storage|floor|42|43|30|7
        mds.bag.2|手提包 2|storage|floor|31|46|26|7
        mds.bag.for.freezer.2|保鲜冰袋 （2）|storage|floor|29|10|34|7
        mds.barcode.scanner|条码扫描枪|storage|floor|10|17|17|7
        mds.basketball|篮球|storage|floor|25|24|24|7
        mds.basketball.hoop.wall|壁挂篮球框|storage|wall|36|38|30|7
        mds.basketball.jersey|篮球球衣|storage|wall|50|57|13|7
        mds.big.trash.can|大号垃圾桶|storage|floor|38|85|58|7
        mds.box|收纳盒|storage|floor|34|35|34|7
        mds.boxedminifigure.1|盒装潮玩手办 1|storage|floor|12|26|19|7
        mds.boxedminifigure.2|盒装潮玩手办 2|storage|floor|12|26|19|7
        mds.boxedminifigure.3|盒装潮玩手办 3|storage|floor|12|26|19|7
        mds.boxedminifigure.4|盒装潮玩手办 4|storage|floor|12|26|19|7
        mds.boxedminifigure.5|盒装潮玩手办 5|storage|floor|12|26|19|7
        mds.boxers.gloves|拳击手套|storage|wall|28|50|18|7
        mds.boxing.gloves|拳击手套|storage|floor|23|19|18|7
        mds.can|易拉罐|storage|floor|6|14|6|7
        mds.candle|香薰蜡烛|storage|floor|14|15|13|7
        mds.candy.cane|圣诞拐杖糖|storage|floor|9|1|3|7
        mds.cereal.box|谷物麦片盒|storage|floor|19|27|4|7
        mds.chips.bag|薯片零食袋|storage|floor|17|7|34|7
        mds.christmascandle1|圣诞香薰蜡烛 1|storage|floor|6|26|6|7
        mds.christmascandle2|圣诞香薰蜡烛 2|storage|floor|33|26|6|7
        mds.circular.candle|圆形香薰蜡烛|storage|floor|9|2|9|7
        mds.closed.box|密封收纳箱|storage|floor|38|32|52|7
        mds.coockie.jar|曲奇饼干玻璃罐|storage|floor|15|23|15|7
        mds.decorative.basket|编织装饰篮|storage|floor|38|25|38|7
        mds.fruit.crate|木质水果筐|storage|floor|51|13|36|7
        mds.fruit.crate.apples|红苹果木筐|storage|floor|42|18|30|7
        mds.fruit.crate.banana.2|香蕉木筐 （2）|storage|floor|42|16|31|7
        mds.fruit.crate.grapes|葡萄木筐|storage|floor|38|9|26|7
        mds.fruit.crate.oranges|鲜橙木筐|storage|floor|43|21|30|7
        mds.fruit.crate.pineapplekiwi.2|菠萝奇异果木筐 （2）|storage|floor|42|24|32|7
        mds.fruit.crate.strawbery|草莓木筐|storage|floor|37|13|29|7
        mds.gasoline.canister.2|金属备用油桶 （2）|storage|floor|25|36|13|7
        mds.glass.bottle|透明玻璃瓶|storage|floor|6|18|6|7
        mds.glass.jar.with.filling|杂粮密封玻璃罐|storage|floor|9|16|9|7
        mds.glass.jars.with.bolts|螺丝零件玻璃罐|storage|floor|13|20|13|7
        mds.gym.bag.1|健身运动包 1|storage|floor|48|27|48|7
        mds.gym.bag.2|健身运动包 2|storage|floor|48|21|47|7
        mds.halloween.candle|万圣节蜡烛|storage|floor|12|16|12|7
        mds.halloween.candle.2|万圣节蜡烛 2|storage|floor|18|38|18|7
        mds.halloween.candle.3|万圣节蜡烛 3|storage|floor|15|17|17|7
        mds.halloween.candy.jar.1|万圣节糖果罐 1|storage|floor|16|29|16|7
        mds.halloween.candy.jar.2|万圣节糖果罐 2|storage|floor|16|25|16|7
        mds.halloween.candy.jar.3|万圣节糖果罐 3|storage|floor|16|29|16|7
        mds.handbag.1|时尚手提包 1|storage|floor|33|18|9|7
        mds.handbags.2|手提包组合 2|storage|floor|22|22|10|7
        mds.ice.cream.box|冰淇淋家庭装桶|storage|floor|35|15|50|7
        mds.jar.3|玻璃储物罐 3|storage|floor|13|15|13|7
        mds.jar.with.sign|标签储物罐|storage|floor|14|17|14|7
        mds.jarclosed|密封储物玻璃罐|storage|floor|12|7|12|7
        mds.jaropened|敞口玻璃罐|storage|floor|12|7|12|7
        mds.laundry.basket|脏衣收纳篮|storage|floor|41|56|33|7
        mds.laundry.basket.small|小号脏衣篮|storage|floor|34|25|51|7
        mds.liquid.jar|玻璃饮料罐|storage|floor|10|18|10|7
        mds.long.bottle.with.liquid.2|长颈玻璃瓶 （2）|storage|floor|14|27|17|7
        mds.longcandle|长杆烛台蜡烛|storage|floor|5|36|5|7
        mds.marker.box|马克笔收纳盒|storage|floor|19|18|9|7
        mds.model.ship.in.a.bottle.fixed|瓶中船模型|storage|floor|32|13|10|7
        mds.money.box.jar|零钱储蓄玻璃罐|storage|floor|12|21|12|7
        mds.oil.can|机油壶|storage|floor|19|34|8|7
        mds.olive.oil.bottle|橄榄油瓶|storage|floor|7|32|7|7
        mds.open.box|敞口收纳盒|storage|floor|36|20|61|7
        mds.paint.bottle|丙烯颜料瓶|storage|floor|14|7|7|7
        mds.paint.water.bottle|洗笔水桶|storage|floor|9|39|14|7
        mds.pasta.box|意大利面包装盒|storage|floor|16|23|7|7
        mds.pasta.jar|意面密封储物罐|storage|floor|10|25|10|7
        mds.perfume.bottle.1|玻璃香水瓶 1|storage|floor|6|11|3|7
        mds.perfume.bottle.2|玻璃香水瓶 2|storage|floor|7|10|3|7
        mds.perfume.bottle.3|玻璃香水瓶 3|storage|floor|6|14|6|7
        mds.pig.money.box|小猪存钱罐|storage|floor|20|19|28|7
        mds.pizza.box|披萨外送盒|storage|floor|37|38|49|7
        mds.plastic.bag.holder|塑料袋收纳盒|storage|floor|35|87|30|7
        mds.protein.shaker.bottle|蛋白粉摇摇杯|storage|floor|8|20|8|7
        mds.round.basket|圆形编织收纳筐|storage|floor|38|43|40|7
        mds.shopping.basket|手提购物篮|storage|floor|45|22|28|7
        mds.shopping.basket.stack|叠放购物篮|storage|floor|46|45|30|7
        mds.small.circular.candle|小圆茶蜡|storage|floor|8|1|8|7
        mds.soda.bottle|汽水玻璃瓶|storage|floor|7|23|7|7
        mds.soft.box|摄影柔光箱|storage|floor|50|167|49|7
        mds.soup.can|浓汤铁皮罐头|storage|floor|9|11|9|7
        mds.sport.bottle|运动水壶|storage|floor|11|26|8|7
        mds.tissue.box|抽纸盒|storage|floor|20|11|11|7
        mds.trash.can|脚踏垃圾桶|storage|floor|26|30|26|7
        mds.trash.can.with.paper|废纸篓|storage|floor|26|30|26|7
        mds.wall.cabinert.3|壁挂储物吊柜 3|storage|wall|60|80|35|7
        mds.waste.container.with.waste.separation.2|分类垃圾桶 （2）|storage|floor|29|77|33|7
        mds.water.bottle|饮用水瓶|storage|floor|10|31|10|7
        mds.water.bottle.transparent|透明玻璃水瓶|storage|floor|7|23|7|7
        mds.wax.candle|柱形白蜡烛|storage|floor|7|10|7|7
        mds.wicker.basket|藤编脏衣篮|storage|floor|40|49|40|7
        mds.wine.bottle.2|红酒瓶 （2）|storage|floor|8|35|8|7
        mds.wine.bottle.horizontal.fixed|壁挂红酒架|storage|floor|9|9|38|7
        mds.wooden.crate|实木收纳箱|storage|floor|37|15|38|7
        mds.xbox.360|游戏主机 360|storage|floor|34|9|32|7
        mds.xbox.s|轻薄款游戏主机|storage|floor|21|21|1|7
        mds.xbox.x|旗舰款游戏主机|storage|floor|23|1|23|7
        """,
        // gym · 健身 · 9 件
        """
        mds.citybike.1|城市通勤自行车 1|gym|floor|40|77|161|7
        mds.dirtbike|越野摩托车|gym|floor|29|67|126|7
        mds.exercise.bicycle|动感单车|gym|floor|55|135|102|7
        mds.punching.bag|立式拳击沙袋|gym|ceiling|30|112|30|7
        mds.wall.mounted.bike|壁挂公路自行车|gym|wall|84|135|46|7
        mds.wall.mounted.skateboard|壁挂滑板|gym|wall|21|87|10|7
        mds.weight.ball|健身药球|gym|floor|32|32|32|7
        mds.weight.bar|举重杠铃杆|gym|floor|151|32|32|7
        mds.weight.plate|杠铃配重片|gym|floor|45|6|45|7
        """,
        // cage · 笼舍 · 7 件
        """
        mds.aquarium.2|生态水族箱 2|cage|floor|31|25|31|7
        mds.aquarium.3|生态水族箱 3|cage|floor|100|50|41|7
        mds.aquarium1|生态水族箱 1|cage|floor|36|59|38|7
        mds.aquarium4.2|生态水族箱 4 （2）|cage|floor|83|38|45|7
        mds.hot.dog|热狗三明治|cage|floor|20|5|8|7
        mds.hotdog.machine|热狗烤肠机|cage|floor|74|49|44|7
        mds.terrarium|玻璃生态缸|cage|floor|57|28|26|7
        """,
        // vehicle · 载具 · 33 件
        """
        mds.beige.cargo|米色货运集装箱|vehicle|floor|36|75|58|7
        mds.beige.cargo.wall.opened|米色敞开集装箱墙|vehicle|wall|27|90|27|7
        mds.car.battery|汽车蓄电池|vehicle|floor|25|21|18|7
        mds.car.lift|汽车举升机|vehicle|floor|181|192|37|7
        mds.car.model.1|跑车模型摆件 1|vehicle|floor|10|8|23|7
        mds.car.model.2|跑车模型摆件 2|vehicle|floor|10|8|26|7
        mds.car.number.plate|复古车牌挂饰|vehicle|floor|1|16|34|7
        mds.car.sign.1|汽车主题灯牌 1|vehicle|floor|1|17|32|7
        mds.card.deck.custom.load|桌面卡牌组|vehicle|floor|8|2|14|7
        mds.cardboard.box.closed|封口瓦楞纸箱|vehicle|floor|48|50|48|7
        mds.cardboard.box.opened|敞口瓦楞纸箱|vehicle|floor|95|50|95|7
        mds.carrier1|宠物航空箱 1|vehicle|floor|30|28|48|7
        mds.carrier2|宠物航空箱 2|vehicle|floor|39|25|26|7
        mds.cars.toys.etc.1|玩具小车套装 1|vehicle|floor|20|13|51|7
        mds.cars.toys.etc.2|玩具小车套装 2|vehicle|floor|32|8|32|7
        mds.cars.toys.etc.3|玩具小车套装 3|vehicle|floor|56|10|56|7
        mds.cars.toys.etc.4|玩具小车套装 4|vehicle|floor|65|32|86|7
        mds.cars.toys.etc.5|玩具小车套装 5|vehicle|floor|28|11|25|7
        mds.cars.toys.etc.6|玩具小车套装 6|vehicle|floor|24|28|17|7
        mds.electric.scooter|电动滑板车|vehicle|floor|47|117|111|7
        mds.graffite.cargo|石墨灰集装箱|vehicle|floor|36|79|58|7
        mds.lego.car|积木跑车模型|vehicle|floor|14|3|8|7
        mds.motorcycle.helmet.2|摩托车全盔 （2）|vehicle|floor|36|29|28|7
        mds.musclecar.1|美式肌肉跑车 1|vehicle|floor|128|90|322|7
        mds.scarecrow|稻草人摆件|vehicle|floor|127|160|58|7
        mds.taro.cards|塔罗牌牌组|vehicle|floor|19|5|23|7
        mds.tire.compressor|车载充气泵|vehicle|floor|54|24|34|7
        mds.tire.wall|壁挂赛车轮胎|vehicle|wall|38|38|21|7
        mds.toolbox.on.wheels|移动工具箱柜|vehicle|floor|72|78|36|7
        mds.toyracingcar|玩具遥控赛车|vehicle|floor|42|8|16|7
        mds.toyracingcarwall|壁挂玩具赛车|vehicle|wall|33|52|6|7
        mds.truck.model.2|重型卡车模型 （2）|vehicle|floor|70|19|13|7
        mds.wheels.on.floor|落地轮胎组|vehicle|floor|51|16|51|7
        """,
        // tool · 工具 · 14 件
        """
        mds.hammer|羊角锤|tool|wall|14|29|3|7
        mds.hammerhorizontal|平放铁锤|tool|floor|29|3|14|7
        mds.kitchen.tool.set.2|厨房炊具挂件组 （2）|tool|floor|21|45|23|7
        mds.screwdriver|螺丝刀|tool|wall|5|31|5|7
        mds.screwdriverhorizontal|平放螺丝刀|tool|floor|30|5|5|7
        mds.toolbox|五金工具箱|tool|floor|24|21|21|7
        mds.toolbox2|五金工具箱 2|tool|floor|43|26|19|7
        mds.toolbox3|五金工具箱 3|tool|floor|47|22|27|7
        mds.tools|维修工具组|tool|floor|34|28|28|7
        mds.tools.on.wall.2|壁挂五金工具板 （2）|tool|wall|189|76|5|7
        mds.wall.mounted.tool.organizer|壁挂工具收纳架|tool|wall|66|66|1|7
        mds.wrench|金属扳手|tool|wall|4|23|1|7
        mds.wrench.set.on.the.wall|壁挂扳手工具组|tool|wall|50|30|4|7
        mds.wrenchhorizontal|平放扳手|tool|floor|23|1|4|7
        """,
        // structure · 结构件 · 44 件
        """
        mds.ceiling.constructions.2|工业风吊顶梁架 （2）|structure|ceiling|187|39|3|7
        mds.day.night.window.covers|日夜蜂巢百叶帘|structure|wall|74|125|6|7
        mds.faucet.wall|入墙式水龙头|structure|wall|19|11|13|7
        mds.fireextinguisherfloor|落地灭火器|structure|floor|11|39|18|7
        mds.fluffy.floor.puzzle|毛绒拼接地垫|structure|floor|60|1|60|7
        mds.frontwingwall|赛车前翼墙饰|structure|wall|114|64|28|7
        mds.garage.door.1|车库卷帘门 1|structure|wall|232|176|5|7
        mds.garage.door.2.2|车库卷帘门 2 （2）|structure|wall|305|182|10|7
        mds.glass.cube.wall|玻璃砖隔断墙|structure|floor|11|90|105|7
        mds.glass.wall.1|透明玻璃隔断墙 1|structure|floor|140|180|3|7
        mds.glass.wall.2|透明玻璃隔断墙 2|structure|floor|120|180|1|7
        mds.gloves.on.wall.2|壁挂工装手套 （2）|structure|wall|15|28|8|7
        mds.indoor.water.fountain|室内禅意流水摆件|structure|floor|51|143|35|7
        mds.knifes.wall|壁挂磁吸刀架|structure|wall|37|27|3|7
        mds.pillar.2|装饰立柱 （2）|structure|floor|33|186|17|7
        mds.rolling.shutter.door|金属卷帘门|structure|wall|183|176|21|7
        mds.skis.on.the.wall|壁挂双板滑雪板|structure|wall|44|109|18|7
        mds.snowboard.on.the.wall|壁挂单板滑雪板|structure|wall|105|35|26|7
        mds.sock.on.wall.1|圣诞壁挂礼物袜 1|structure|wall|18|28|5|7
        mds.sock.on.wall.2.3|圣诞壁挂礼物袜 2 （3）|structure|wall|18|28|5|7
        mds.spideronwall|万圣节墙面蜘蛛|structure|floor|1|21|17|7
        mds.spiral.staircase|旋转楼梯|structure|floor|103|232|104|7
        mds.stairs|直跑楼梯|structure|floor|64|259|204|7
        mds.stairs.2|直跑楼梯 2|structure|floor|65|241|207|7
        mds.stairs1|直跑楼梯 1|structure|floor|53|27|26|7
        mds.storefront.door|商铺玻璃门|structure|wall|80|179|10|7
        mds.sweedesh.wall|肋木攀爬健身墙|structure|wall|89|180|36|7
        mds.sword.on.the.wall|壁挂西洋佩剑|structure|wall|19|90|4|7
        mds.wall.katana|壁挂武士刀架|structure|wall|84|7|5|7
        mds.wall.soafa.fixed|卡座靠墙沙发|structure|wall|78|57|69|7
        mds.wall.surf.board|壁挂冲浪板|structure|wall|37|143|2|7
        mds.wall.vent|墙面排风口|structure|wall|27|27|2|7
        mds.wallbat|万圣节墙面蝙蝠|structure|floor|1|21|39|7
        mds.webonwall|万圣节蜘蛛网墙饰|structure|wall|40|38|1|7
        mds.wheel.on.wall|壁挂跑车轮毂|structure|wall|51|51|17|7
        mds.wheel.wall1|轮胎装饰墙 1|structure|wall|32|32|3|7
        mds.wheel.wall2|轮胎装饰墙 2|structure|wall|41|22|8|7
        mds.wheel.wall3|轮胎装饰墙 3|structure|wall|37|23|4|7
        mds.wheel.wall4|轮胎装饰墙 4|structure|wall|36|26|9|7
        mds.wheel.wall5|轮胎装饰墙 5|structure|wall|32|32|3|7
        mds.window.bay1|飘窗休闲榻 1|structure|floor|244|192|38|7
        mds.window.bay2|飘窗休闲榻 2|structure|floor|180|73|62|7
        mds.window.bay3.2|飘窗休闲榻 3 （2）|structure|floor|228|197|43|7
        mds.window.bay4|飘窗休闲榻 4|structure|floor|127|69|56|7
        """,
    ]
}
