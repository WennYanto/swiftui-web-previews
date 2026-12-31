// Layouts to compare. `probe` reports where a view ends up; Apple/ and Ours/ each have their own version of it.
import SwiftUI

struct Cases: View {
  var body: some View {
    ZStack(alignment: .topLeading) {
      Group { Stacks(); Flexibility(); Priorities(); Spacers() }.frame(width: 400, height: 800)
      Group { Frames(); Limits(); Paddings(); Overlaps() }.frame(width: 400, height: 800)
      Group { Layers(); Shapes(); Scrolling(); Lists(); Sideways() }.frame(width: 400, height: 800)
    }
    .frame(width: 400, height: 800)
  }
}

struct Stacks: View {
  var body: some View {
    VStack(alignment: .leading, spacing: 5) {
      Color.red.frame(width: 50, height: 20).probe("stacks.leading")
      HStack(alignment: .bottom) {
        Color.red.frame(width: 30, height: 40).probe("stacks.tall")
        Color.red.frame(width: 30, height: 10).probe("stacks.bottom")
        Color.red.frame(width: 30, height: 10).offset(x: 3, y: -4).probe("stacks.offset")
      }.probe("stacks.row")
      VStack(alignment: .trailing) {
        Color.red.frame(width: 90, height: 10)
        Color.red.frame(width: 20, height: 10).probe("stacks.trailing")
      }
    }.probe("stacks.all")
  }
}

struct Flexibility: View {
  var body: some View {
    VStack(spacing: 10) {
      HStack(spacing: 10) {
        Color.red.probe("flexible.color")
        Color.red.frame(maxWidth: 40).probe("flexible.capped")
        Color.red.frame(minWidth: 200).probe("flexible.wide")
        Color.red.frame(width: 25).probe("flexible.fixed")
      }.frame(height: 50)
      HStack(spacing: 0) {
        Color.red.frame(minWidth: 300).probe("flexible.large")
        Color.red.frame(minWidth: 150).probe("flexible.over")
      }.frame(height: 50).probe("flexible.overflow")
      HStack(spacing: 0) {
        Color.red.frame(minWidth: 60).probe("flexible.a")
        Color.red.probe("flexible.b")
        Color.red.frame(minWidth: 90, maxWidth: 180).probe("flexible.c")
        Color.red.frame(minWidth: 120).probe("flexible.d")
        Color.red.frame(minWidth: 10, maxWidth: 100).probe("flexible.e")
      }.frame(width: 390, height: 10)
      HStack(spacing: 0) {
        HStack { Color.red.probe("flexible.nestedA"); Color.red.frame(width: 50) }
        VStack { Color.red.frame(minWidth: 70).probe("flexible.nestedB"); Color.red.frame(width: 120) }
      }.frame(height: 30)
      Color.red.probe("flexible.rest")
    }
  }
}

struct Priorities: View {
  var body: some View {
    HStack {
      Color.red.probe("priority.low")
      Color.red.frame(maxWidth: 220).layoutPriority(1).probe("priority.high")
      Color.red.frame(minWidth: 40).probe("priority.least")
    }.frame(width: 300, height: 30)
  }
}

struct Spacers: View {
  var body: some View {
    VStack {
      HStack {
        Color.red.frame(width: 20, height: 20).probe("spacers.start")
        Spacer()
        Color.red.frame(width: 20, height: 20).probe("spacers.end")
      }.probe("spacers.row")
      HStack(spacing: 0) {
        Color.red.frame(width: 95, height: 20)
        Spacer()
        Color.red.frame(width: 20, height: 20).probe("spacers.squeezed")
      }.frame(width: 100).probe("spacers.narrow")
      Spacer(minLength: 100)
      HStack { Spacer(); Color.red.frame(width: 40, height: 20).probe("spacers.right") }
      HStack { Color.red.probe("spacers.color"); Spacer() }.frame(height: 20)
      Group {
        HStack(spacing: 10) { Color.red.probe("spacers.spaced"); Spacer(); Color.red.frame(width: 9) }
        HStack { Color.red.probe("spacers.none"); Spacer(minLength: 0); Color.red.frame(width: 9) }
        HStack { Color.red.probe("spacers.two"); Spacer(); Spacer(); Color.red.frame(width: 9); Color.red.frame(width: 9) }
        HStack { Color.red.probe("spacers.framed"); Spacer().frame(width: 12); Color.red.frame(width: 9) }
        HStack { Spacer().layoutPriority(1); Color.red.probe("spacers.first") }
      }.frame(height: 10)
    }.probe("spacers.all")
  }
}

struct Frames: View {
  var body: some View {
    VStack(spacing: 1) {
      Color.red.frame(width: 30, height: 10).probe("frames.inner")
        .frame(width: 100, height: 40, alignment: .bottomTrailing).probe("frames.outer")
      Color.red.frame(width: 80, height: 10).probe("frames.larger").frame(width: 40, height: 20, alignment: .leading)
      Color.red.frame(width: 30).probe("frames.openInner").frame(height: 50).probe("frames.open")
    }.frame(width: 200, height: 300, alignment: .topLeading)
  }
}

struct Limits: View {
  var body: some View {
    VStack(spacing: 1) {
      box.frame(maxWidth: .infinity).probe("limits.infinite")
      box.frame(maxWidth: 100, alignment: .leading).probe("limits.max")
      box.frame(minWidth: 100).probe("limits.min")
      box.frame(minWidth: 10, maxWidth: 20).probe("limits.smaller")
      Color.red.frame(minWidth: 50, idealWidth: 70, maxWidth: 90, minHeight: 5, idealHeight: 9, maxHeight: 12).probe("limits.all")
      box.frame(minHeight: 25, alignment: .bottom).probe("limits.minHeight")
      box.frame(maxHeight: .infinity, alignment: .top).probe("limits.tall")
    }
  }
  private var box: some View { Color.red.frame(width: 30, height: 10).probe("limits.box") }
}

struct Paddings: View {
  var body: some View {
    VStack(spacing: 0) {
      Color.red.frame(width: 30, height: 10).probe("padding.box").padding().probe("padding.standard")
      Color.red.padding(4).frame(width: 60, height: 30).probe("padding.inside")
      Color.red.probe("padding.edgesInner").padding(.horizontal, 30).padding(.top, 7).frame(height: 40).probe("padding.edges")
      Color.red.frame(width: 10, height: 10).padding(EdgeInsets(top: 1, leading: 2, bottom: 3, trailing: 4)).probe("padding.insets")
    }
  }
}

struct Overlaps: View {
  var body: some View {
    ZStack(alignment: .topTrailing) {
      Color.red.frame(width: 100, height: 60).probe("overlap.large")
      Color.red.frame(width: 20, height: 20).probe("overlap.corner")
      Color.red.frame(maxWidth: 70, maxHeight: 200).probe("overlap.flexible")
    }.probe("overlap.all")
  }
}

struct Layers: View {
  var body: some View {
    VStack {
      Color.red.frame(width: 60, height: 40)
        .background(Color.blue.probe("layers.fill"))
        .background(alignment: .bottomTrailing) { Color.blue.frame(width: 80, height: 10).probe("layers.behind") }
        .overlay(alignment: .topLeading) { Color.blue.frame(width: 10, height: 10).probe("layers.badge") }
        .probe("layers.all")
      Color.red.frame(width: 60, height: 40).cornerRadius(8).shadow(radius: 4).opacity(0.5).probe("layers.effects")
    }
  }
}

struct Shapes: View {
  var body: some View {
    VStack(spacing: 3) {
      HStack(spacing: 4) {
        Circle().probe("shapes.circle")
        Rectangle().probe("shapes.rectangle")
        Capsule().frame(width: 30).probe("shapes.capsule")
      }.frame(width: 150, height: 40)
      Circle().strokeBorder(Color.red, lineWidth: 2).frame(width: 20, height: 40).probe("shapes.border")
      ZStack { Circle().fill(Color.red).probe("shapes.filled") }.frame(width: 90, height: 30)
    }
  }
}

struct Scrolling: View {
  var body: some View {
    ScrollView {
      Color.red.frame(width: 70, height: 100).probe("scroll.first")
      Color.red.probe("scroll.color")
      HStack { Color.red.probe("scroll.row"); Color.red.frame(height: 30) }
      HStack(alignment: .bottom) {
        VStack(alignment: .leading) { Color.red.probe("scroll.column"); Color.red.frame(width: 33, height: 12) }
        Color.red.frame(width: 20, height: 60)
        Circle().probe("scroll.circle")
        ZStack { Color.red.frame(maxHeight: 25).probe("scroll.capped") }
      }.probe("scroll.mixed")
      Rectangle().frame(height: 900).probe("scroll.long")
    }.frame(width: 300, height: 200).probe("scroll.all")
  }
}

struct Sideways: View {
  var body: some View {
    ScrollView(.horizontal) {
      HStack(spacing: 6) {
        Color.red.probe("sideways.color")
        VStack { Color.red.probe("sideways.column"); Color.red.frame(width: 80, height: 10) }
        Color.red.frame(width: 700, height: 30).probe("sideways.long")
      }
    }.frame(width: 200, height: 90).probe("sideways.all")
  }
}

struct Lists: View {
  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      ForEach(1..<4) { index in
        Color.red.frame(width: Double(index) * 10, height: 10).probe("lists.\(index)")
        if index == 2 {
          Color.red.frame(width: 5, height: 5).probe("lists.if")
        } else if index == 1 {
          EmptyView()
        }
      }
      Group {
        Color.red.frame(width: 11, height: 3)
        Color.red.frame(width: 12, height: 3)
      }.padding(1).probe("lists.group")
    }.probe("lists.all")
  }
}
