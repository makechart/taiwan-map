module.exports =
  pkg:
    name: 'taiwan-map', version: '0.0.1'
    # lite: 不帶 d3 的 base. 補間改用 chart.anim, 可以逐格錄影 ( 見 @plotdb/chart utils/anim )
    extend: {name: "@makechart/base", version: "^0.2.2", path: "lite/index.html"}
    # pdmaptw 用 d3-geo ( 投影 / path ) 與 d3-selection, 依相依順序載入, 不需要 d3 core
    dependencies: [
    * name: \topojson-client, version: "3.1.0", path: "dist/topojson-client.min.js", async: false
    * name: \d3-array, version: "3.2.4", path: "dist/d3-array.min.js", async: false
    * name: \d3-geo, version: "3.1.1", path: "dist/d3-geo.min.js", async: false
    * name: \d3-selection, version: "3.0.0", path: "dist/d3-selection.min.js", async: false
    ]
  init: ({root, ctx, pubsub, data, manager}) ->
    mod {ctx, data, manager, cls: @_instance.block}
      .then (m) -> pubsub.fire \init, mod: m .then ~> it.0

mod = ({ctx, data, manager, cls}) ->
  {chart, d3, ldcolor, topojson} = ctx
  {format: {d3: fmt}, color: {turbo}} = chart.utils
  # 地圖的 path 由 pdmaptw 建立, 資料 ( feature ) 掛在 __data__ 上
  paths = (svg) -> Array.from(svg.querySelectorAll \path)
  <~ Promise.resolve!then _
  level = data.level or 'county'
  # we want to change libs dynamically so we have to load them here.
  libs = [
    {name: "pdmaptw", version: "main", path: "index.min.js", async: false}
    {name: "pdmaptw", version: "main", path: "#level.map.js"}
  ]
  ({pdmaptw}) <- manager.rescope.load libs, cls.context! .then _
  ({meta, topo}) <- pdmaptw.get(level).then _
  names = topo.objects.pdmaptw.geometries.map (g) ->
    <[c t v]>
      .map (n) -> g.properties[n]
      .filter -> it?
      .map -> meta.name[it]
      .join('')
  sample: ->
    pdmaptw.get(level).then ({meta, topo}) ->
      raw: names.map ->
        val: (100 * Math.random!).toFixed(2)
        name: pdmaptw.normalize it
        cat: "P#{Math.ceil(5 * Math.random!)}"
      binding:
        #color: {key: \val}
        cat: {key: \cat}
        name: {key: \name}
  config: chart.utils.config.from({
    preset: \default
    tip: \tip
  }) <<< {
    border:
      color: type: \color, default: \#fff
      width: type: \number, default: 1, min: 0, max: 100, step: 0.5, desc: {en: "width of the borders between regions ( px )", "zh-TW": "區塊之間邊界的粗細 ( px )"}
      linejoin: type: \choice, values: <[round bevel miter]>, default: \round, desc: {en: "shape of the border corners", "zh-TW": "邊界轉角的形狀"}
    legend: {} <<< chart.utils.config.preset.legend <<< {
      format: type: \format, default: '.2r', desc: {en: "number format of the range labels in the legend", "zh-TW": "圖例中區間標籤的數值格式"}
      ticking:
        exp: type: \number, default: 0, min: -1, max: 1, step: 0.01, desc: {en: "how the legend ranges grow: 0 keeps them equal, positive makes the low ranges narrower, negative makes the high ranges narrower", "zh-TW": "圖例區間的分布：0 等寬，正值讓低值的區間較窄，負值讓高值的區間較窄"}
    }
  }
  # 段落 ( tab ) 的說明, key 是段落的路徑. preset 的段落由 chart.utils.config.tabinfo 掛上來, 共用的 common 由核心補
  tabinfo: chart.utils.config.tabinfo({tip: \tip, legend: \legend}) <<<
    border: desc: {en: "the borders between regions", "zh-TW": "區塊之間的邊界"}
    "legend/ticking": desc: {en: "how the value ranges in the legend are split", "zh-TW": "圖例數值區間的切分方式"}
  dimension:
    name: {type: \N, name: "縣市"}
    color: {type: \R, name: "顏色/數值"}
    cat: {type: \C, name: "顏色/分類"}
  init: ->
    @tint = tint = new chart.utils.tint!
    @g = @layout.get-group \view
    @obj = new pdmaptw {root: @g, type: level}
    @scale = scale = {color: turbo}
    @legend = new chart.utils.legend do
      root: @root
      name: \legend
      layout: @layout
      shape: (d) -> @setAttribute \fill, tint.get(d.key)
    @legend.on \select, ~> @bind!; @resize!; @render!
    @tip = new chart.utils.tip {
      root: @root,
      accessor: ({evt}) ~>
        if !(evt.target and data = evt.target.__data__) => return null
        return {
          name: data.data.name
          value: (
            if @use-color =>
              if isNaN(data.data.color) => '-'
              else fmt(@cfg.tip.format or '.2r')(data.data.color)
            else data.data.cat
          )
        }
      range: ~> return @layout.get-node \view .getBoundingClientRect!
    }
    @obj.init!then ~>
      paths(@svg).map -> it.setAttribute \opacity, 0
      @obj.fit {node: @g, box: @layout.get-node(\view).getBoundingClientRect!}

  # 宣告這張圖自己會發 filter. 縣市點選跟 pie 的 wedge 點選是同一種東西.
  filter: (filters, internal) ->


  parse: ->
    @tint.reset!
    @extent = c: [undefined, undefined]
    prefix = (level or '').split('/')[* - 1] or ''
    paths(@svg).map (n) ~>
      d = n.__data__
      d.data = @data.filter(->
        # 名字要正規化才對得上地圖 ( 臺 / 台 ), 但對外發 filter 要用原本的值,
        # 所以先留一份 _name
        if !(it._name?) => it._name = (if it.name? => it.name else '')
        it.name = it._name.replace /臺/g,'台'
        it.name == d.properties.name or "#prefix#{it.name}" == d.properties.name
      ).0 or {name: d.properties.name}
      if !(@extent.c.0?) or d.data.color < @extent.c.0 => @extent.c.0 = d.data.color
      if !(@extent.c.1?) or d.data.color > @extent.c.1 => @extent.c.1 = d.data.color
    @legend.config(@cfg.legend)

  resize: ->
    @root.querySelector('.pdl-layout').classList.toggle \legend-bottom, (@cfg.legend.position == \bottom)
    @legend.update false
    @tip.toggle(if @cfg.{}tip.enabled? => @cfg.tip.enabled else true)
    @obj.fit @layout.get-box \view
    pal = if @cfg.palette => @cfg.palette.colors else <[#f00 #999 #00f]>
    len = pal.length

    @use-color = @binding.color?
    # palette 要在圖例之前 set: 圖例 ( 類別依資料出現的順序 ) 先拿色, 地圖照地理順序畫.
    # 之後才 set 的話, 換 palette 時 reset 掉圖例分到的, 顏色就跟著畫了幾次而變
    @tint.set @cfg.palette

    if @use-color =>
      unit = (if @binding.color.unit => that else '')
      try
        format = fmt(@cfg.legend.format or '.2f')
      catch e
        format = fmt('.1f')

      {ticks, extent, labels} = chart.utils.tick do
        extent: @extent.c
        len: len
        legend: {range: true, format, unit}
        exp: (@cfg.legend.ticking or {}).exp or 0

      @tint.mode chart.utils.tint.mode.ranges
      @tint.extent ticks
      @legend.data labels
    else if @binding.cat =>
      @tint.mode chart.utils.tint.mode.ordinal
      ticks = Array.from(new Set(@data.map -> it.cat)).map -> {key: it, text: it}
      @legend.data ticks

    @obj.fit {node: @g, box: @layout.get-box(\view)}

  render: ->
    if !@obj.scale => return
    self = @
    picked-of = (d) ~> @local.picked-of d
    paths(@svg).map (n) ~>
      d = n.__data__
      # 同 d3 的 .on: 每次 render 換掉 handler, 不重複掛
      if !n._click => n.addEventListener \click, (e) -> n._click e
      n._click = (e) -> self.local.toggle-select e, (n.__data__ or d)
      n.style.cursor = \pointer
      op = picked-of d
      @anim.tween n, {
        fill: (
          if @use-color => (if !@extent.c.0? => '#fff' else @tint.get d.data.color)
          else @tint.get d.data.cat
        )
        opacity: (
          if @use-color => (if @legend.is-selected d.data.color => op else op * 0.1)
          else if @legend.is-selected d.data.cat => op
          else op * 0.1
        )
        "fill-opacity": (
          if @use-color =>
            if !@extent.c.0? => 0
            else if @cfg.dim-empty => (if d.data.color? => 1 else 0.2) else 1
          else if @cfg.dim-empty => (if d.data.cat? => 1 else 0.2) else 1
        )
        stroke: @cfg.border.color
        "stroke-width": (@cfg.border.width / @obj.scale!)
        "stroke-linejoin": @cfg.border.linejoin
      }, {duration: 350}
    @legend.render!

  # 這張圖自己的工具方法. `local` 是核心保留給圖表的位置, 核心不管裡面有什麼,
  # 建構時會綁到實例上, 所以呼叫端寫 `@local.xxx()` 就好
  local:

    # 單擊只選這一個, shift 增刪, 再點一次選到只剩自己的那個就清空 ( 與 pie 一致 )
    toggle-select: (evt, d) ->
      key = (d.data or {})._name
      if !key? => return
      vs = (((@binding.name or {}).filter or {}).value or []).slice!
      vs = if evt and evt.shiftKey =>
        if key in vs => vs.filter (-> it != key) else vs ++ [key]
      else if vs.length == 1 and vs.0 == key => []
      else [key]
      @filter {name: (if vs.length => {type: \index, value: vs} else undefined)}, true

    # 這一塊有沒有被選中. f 是 [] 表示「什麼都沒選」, 跟「沒有篩選」不一樣
    picked-of: (d) ->
      f = ((@binding.name or {}).filter or {}).value
      if !f => return 1
      if ((d.data or {})._name) in f => 1
      else (((@cfg.common or {}).subset or {}).opacity ? 0.2)
