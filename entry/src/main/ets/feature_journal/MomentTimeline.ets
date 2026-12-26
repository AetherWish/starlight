import { hiRes } from '../playback_service/Policy'
import { bitrateText, depthText, rateText } from '../feature_player/TrackDetails'
import { AppIcon } from '../common/AppIcon'
import { GlassDepth, GlassModifier } from '../common/Immersive'
import { Moment } from './JournalModels'
import { JournalViewModel } from './JournalViewModel'
import { PlayerViewModel } from '../feature_player/PlayerViewModel'

@Component
export struct MomentTimeline {
  @ObjectLink vm: JournalViewModel
  @ObjectLink player: PlayerViewModel

  @Prop glass: boolean = false
  @Prop ticksOnly: boolean = false

  build() {
    Column() {
      if (this.ticksOnly) {
        Stack({ alignContent: Alignment.Start }) {
          ForEach(this.vm.ticks, (tick: number) => {
            Row().borderRadius(6).width(5).height(5).backgroundColor('#FFDD87').position({ x: (tick * 100 / 64) + '%', y: 0 })
          }, (tick: number) => tick.toString())
        }.height(5).width('100%').hitTestBehavior(HitTestMode.None)
      } else {
        Row({ space: 4 }) {
          Button() {
            AppIcon({ glyph: this.vm.ticks.length ? $r('sys.symbol.star_fill') : $r('sys.symbol.star'),
              iconSize: 19, tint: '#FFDD87' })
          }.id('markMoment').height(28).width(44).padding(0).responseRegion({ x: 0, y: -4, width: 44, height: 36 })
            .backgroundColor(this.glass ? Color.Transparent : '#25000000')
            .attributeModifier(new GlassModifier(GlassDepth.Thin, true, undefined, this.glass))
            .accessibilityText($r('app.string.journal_mark')).enabled(!this.vm.busy)
            .gesture(GestureGroup(GestureMode.Exclusive,
              LongPressGesture().onAction(() => { this.vm.mark(this.player, true) }),
              TapGesture().onAction(() => { this.vm.mark(this.player, false) })))
        }
      }
    }.width('100%')
  }
}

@Component
export struct MomentNotice {
  @Prop still: boolean = false
  @ObjectLink player: PlayerViewModel
  @ObjectLink vm: JournalViewModel
  @Prop glass: boolean = false

  @Builder
  actions(m: Moment) {
    Row({ space: 2 }) {
      Text($r('app.string.journal_recorded')).layoutWeight(1).textAlign(TextAlign.Start)
        .fontColor(Color.White).maxLines(2).fontSize(12).maxFontScale(1.4)
      Button($r('app.string.journal_write')).id('momentWrite').fontSize(13).fontWeight(FontWeight.Medium)
        .height(34).padding({ left: 6, right: 6 }).backgroundColor(Color.Transparent).fontColor('#FFDD87')
        .stateEffect(false).maxFontScale(1.3).onClick(() => {
          if (this.vm.notice?.id !== m.id) { return }
          this.vm.showTrack(true)
          this.vm.edit(m)
        })
      Button($r('app.string.journal_revert')).id('momentUndo').fontSize(13).fontWeight(FontWeight.Medium)
        .height(34).padding({ left: 6, right: 6 }).backgroundColor(Color.Transparent).fontColor(Color.White)
        .stateEffect(false).maxFontScale(1.3).onClick(() => {
          if (this.vm.notice?.id === m.id) { this.vm.remove(m.id) }
        })
    }.padding({ left: 12, right: 6, top: 1, bottom: 1 }).borderRadius(18)
      .backgroundColor(this.glass ? Color.Transparent : '#BE17202D')
      .attributeModifier(new GlassModifier(GlassDepth.Regular, false, '#B017202D', this.glass, false))
      .constraintSize({ maxWidth: 344 }).width('100%').enabled(!this.vm.busy)
      .transition(TransitionEffect.translate({ y: 6 }).combine(TransitionEffect.opacity(0))
        .animation({ duration: this.still ? 0 : 200, curve: Curve.EaseOut }))
  }

  build() {
    Stack() {
      if (!this.vm.notice) {
        Row({ space: 6 }) {
          Text((hiRes(this.player.details.sampleRate, this.player.details.sampleDepth) ? 'Hi-Res · ' : '') +
            rateText(this.player.details.sampleRate) + ' · ' + depthText(this.player.details.sampleDepth) +
            ' · ' + bitrateText(this.player.details.bitrate)).fontSize(11).fontColor('#DAFFFFFF').maxLines(1)
            .flexShrink(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.player.fading) {
            Text($r('app.string.fading_now')).fontSize(11).fontColor(Color.White).maxLines(1)
          }
        }.width('100%').justifyContent(FlexAlign.Center)
          .transition(TransitionEffect.opacity(0).animation({ duration: this.still ? 0 : 150 }))
      }
      // Rebind both callbacks even when two inserts finish in the same UI frame.
      ForEach(this.vm.notice ? [this.vm.notice] : [], (moment: Moment) => {
        this.actions(moment)
      }, (moment: Moment) => moment.id.toString())
    }.width('100%').constraintSize({ minHeight: 36 })
  }
}
