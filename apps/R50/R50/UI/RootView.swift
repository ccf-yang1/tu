import SwiftUI

struct RootView: View {
    var body: some View {
        TabView {
            DeskView()
                .tabItem { Label("拍摄台", systemImage: "camera.fill") }
            BasicsView()
                .tabItem { Label("基础知识", systemImage: "book.fill") }
            LensView()
                .tabItem { Label("我的镜头", systemImage: "camera.metering.center.weighted") }
        }
        .tint(DS.red)
    }
}
