package.preload['reformat_graphviz'] =
  function(...)
    require('workshop.base')
    local parse_dot = request('!.convert.graphviz_from_str')
    local compile_dot = request('!.convert.graphviz_to_str')
    return
      function(input_str)
        local ast = parse_dot(input_str)
        if not ast then
          return ''
        end
        return compile_dot(ast, margin)
      end
  end
package.preload['workshop.base'] =
  function(...)
    local split_name
    local base_prefix
    local request
    local stack_init
    local stack_add
    local stack_remove
    do
      local str_match = string.match
      local str_find = string.find
      local str_sub = string.sub
      local tbl_pack = table.pack
      local tbl_unpack = table.unpack
      local require = require
      local empty = ''
      local stack_get
      do
        local names
        local depth
        stack_init =
          function()
            names = { }
            depth = 1
          end
        stack_get =
          function()
            return names[depth]
          end
        stack_add =
          function(prefix, name)
            depth = depth + 1
            names[depth] = { prefix = prefix, name = name }
          end
        stack_remove =
          function()
            depth = depth - 1
          end
      end
      local get_caller_prefix =
        function()
          local name_rec = stack_get()
          if not name_rec then
            return empty
          end
          return name_rec.prefix
        end
      do
        local prefix_name_capture = '^(.+%.)([^%.]+)$'
        split_name =
          function(qualified_name)
            local prefix, name =
              str_match(qualified_name, prefix_name_capture)
            if not prefix then
              prefix = empty
              if str_find(qualified_name, '%.') then
                name = empty
              else
                name = qualified_name
              end
            end
            return prefix, name
          end
      end
      local apply_rel_prefix
      do
        local uplevel_capture = '(.+%.)[^%.]-%.$'
        apply_rel_prefix =
          function(base_prefix, rel_prefix)
            while (str_sub(rel_prefix, 1, 2) == '^.') do
              if (base_prefix == empty) then
                error("Link is outside of caller's prefix.")
              end
              base_prefix =
                str_match(base_prefix, uplevel_capture) or empty
              rel_prefix = str_sub(rel_prefix, 3)
            end
            return base_prefix .. rel_prefix
          end
      end
      local get_require_name =
        function(qualified_name)
          local caller_prefix
          local is_absolute_name =
            (str_sub(qualified_name, 1, 2) == '!.')
          if is_absolute_name then
            qualified_name = str_sub(qualified_name, 3)
            caller_prefix = base_prefix
          else
            caller_prefix = get_caller_prefix()
          end
          local prefix, name = split_name(qualified_name)
          prefix = apply_rel_prefix(caller_prefix, prefix)
          return prefix .. name
        end
      request =
        function(qualified_name)
          local require_name = get_require_name(qualified_name)
          stack_add(split_name(require_name))
          local results = tbl_pack(require(require_name))
          stack_remove()
          return tbl_unpack(results)
        end
    end
    do
      local our_require_name = (...)
      base_prefix = split_name(our_require_name)
      _G['request'] = request
      stack_init()
      stack_add(empty, our_require_name)
      request('!.system.install_is_functions')()
      request('!.system.install_assert_functions')()
      _G['new'] = request('!.table.new')
      stack_remove()
    end
  end
package.preload['workshop.concepts.format_tree'] =
  function(...)
    local margin
    local no_options
    local fits =
      function(printer)
        return no_options or (printer:get_width() <= margin)
      end
    local render_string =
      function(str, printer)
        if not str then
          return
        end
        if not printer:on_clean_line() then
          printer:add_to_curline(' ')
        end
        printer:add_to_curline(str)
        if not fits(printer) then
          return
        end
        return true
      end
    local render_ghost_oneline
    local render_shell_oneline
    do
      render_ghost_oneline =
        function(item, printer)
          if is_string(item) then
            return render_string(item, printer)
          elseif is_table(item) then
            return render_shell_oneline(item, printer)
          end
        end
      render_shell_oneline =
        function(list, printer)
          local prefix = list.options and list.options.starter
          local postfix = list.options and list.options.ender
          local has_bounds = prefix and postfix
          local sep_str
          local glue_sep
          do
            local separator = list.options and list.options.separator
            sep_str = separator and separator.str
            glue_sep = separator and separator.glue
          end
          if has_bounds then
            if not render_string(prefix, printer) then
              return
            end
          end
          for idx, item in ipairs(list) do
            if (idx > 1) and sep_str then
              if not glue_sep then
                printer:add_to_textline(' ')
              end
              printer:add_to_textline(sep_str)
              if not fits(printer) then
                return
              end
            end
            if not render_ghost_oneline(item, printer) then
              return
            end
          end
          if has_bounds then
            if not render_string(postfix, printer) then
              return
            end
          end
          return true
        end
    end
    local try =
      function(render_fn, item, printer)
        local trial = printer:seed()
        if not render_fn(item, trial) then
          return
        end
        if not fits(trial) then
          return
        end
        printer:graft(trial)
        return true
      end
    local render_ghost_variative
    local render_shell_variative
    do
      render_ghost_variative =
        function(item, printer)
          if is_string(item) then
            if
              no_options or not try(render_ghost_oneline, item, printer)
            then
              printer:request_clean_line()
              render_ghost_oneline(item, printer)
            end
          elseif is_table(item) then
            if
              no_options or not try(render_shell_oneline, item, printer)
            then
              printer:request_clean_line()
              if
                no_options or
                not try(render_shell_oneline, item, printer)
              then
                local ok = render_shell_variative(item, printer)
                printer:request_clean_line()
                return ok
              end
            end
          end
          return true
        end
      render_shell_variative =
        function(list, printer)
          local prefix = list.options and list.options.starter
          local postfix = list.options and list.options.ender
          local has_bounds = prefix and postfix
          local do_not_wrap = list.options and list.options.do_not_wrap
          local sep_str
          local glue_sep
          local sep_may_hang
          do
            local separator = list.options and list.options.separator
            if separator then
              sep_str = separator.str
              glue_sep = separator.glue
              sep_may_hang = separator.may_hang and has_bounds
            end
          end
          local indented = false
          local completed = (#list == 0)
          if has_bounds then
            printer:request_clean_line()
            if not render_string(prefix, printer) then
              return
            end
            printer:inc_indent()
          end
          printer:request_clean_line()
          for idx, item in ipairs(list) do
            if do_not_wrap then
              printer:request_clean_line()
            end
            if (idx == 2) and not has_bounds then
              printer:inc_indent()
              indented = true
            end
            if not render_ghost_variative(item, printer) then
              break
            end
            if sep_str then
              if (idx < #list) or sep_may_hang then
                if not glue_sep then
                  printer:add_to_textline(' ')
                end
                printer:add_to_textline(sep_str)
                if not fits(printer) then
                  break
                end
              end
            end
            if (idx == #list) then
              completed = true
            end
          end
          if indented then
            printer:dec_indent()
          end
          if has_bounds then
            printer:dec_indent()
            printer:request_clean_line()
            if not render_string(postfix, printer) then
              return
            end
            printer:request_clean_line()
          end
          return completed and fits(printer)
        end
    end
    local default_margin = 64
    local text_block = request('!.concepts.text_block')
    return
      function(tree, options)
        margin = options and options.margin or default_margin
        local printer = text_block.create('  ')
        no_options = false
        if not try(render_ghost_variative, tree, printer) then
          no_options = true
          render_ghost_variative(tree, printer)
        end
        printer:request_clean_line()
        return printer:get_text()
      end
  end
package.preload['workshop.concepts.indent'] =
  function(...)
    local get_indent_level =
      function(me)
        return me[2]:get_value()
      end
    local set_indent_level =
      function(me, level)
        me[2]:set_value(level)
      end
    local to_string
    do
      local str_rep = string.rep
      to_string =
        function(me)
          return str_rep(me[1], me[2]:get_value())
        end
    end
    local inc =
      function(me)
        set_indent_level(me, get_indent_level(me) + 1)
      end
    local dec =
      function(me)
        set_indent_level(me, get_indent_level(me) - 1)
      end
    local interface
    local create
    do
      local range_point_class = request('!.concepts.range_point')
      local attach_methods = request('!.table.attach_methods')
      create =
        function(indent_chunk, min_indent, max_indent)
          local range_point =
            range_point_class.create(min_indent, max_indent)
          local me = { indent_chunk, range_point }
          attach_methods(me, interface)
          return me
        end
    end
    interface =
      {
        create = create,
        get_indent_level = get_indent_level,
        set_indent_level = set_indent_level,
        to_string = to_string,
        inc = inc,
        dec = dec,
      }
    return interface
  end
package.preload['workshop.concepts.range_point'] =
  function(...)
    local get_min_value =
      function(me)
        return me[1]
      end
    local get_max_value =
      function(me)
        return me[2]
      end
    local get_value
    local set_value
    do
      local constrain = request('!.number.constrain')
      get_value =
        function(me)
          return constrain(me[3], me[1], me[2])
        end
      set_value =
        function(me, value)
          me[3] = constrain(value, me[1], me[2])
        end
    end
    local interface
    local create
    do
      local attach_methods = request('!.table.attach_methods')
      create =
        function(min_value, max_value)
          local me = { min_value, max_value, min_value }
          attach_methods(me, interface)
          return me
        end
    end
    interface =
      {
        create = create,
        get_min_value = get_min_value,
        get_max_value = get_max_value,
        get_value = get_value,
        set_value = set_value,
      }
    return interface
  end
package.preload['workshop.concepts.text_block'] =
  function(...)
    local newline = request('!.concepts.ascii.chars').newline
    local flush
    do
      local rtrim = request('!.string.trim_tail')
      local str_rep = string.rep
      flush =
        function(me)
          me[5]:write(rtrim(me[1]))
          me[5]:write(str_rep(newline, me[2]))
          me[1] = ''
          me[2] = 0
        end
    end
    local add_to_textline
    do
      local utf8_len = utf8.len
      local str_len = string.len
      local max = math.max
      add_to_textline =
        function(me, str)
          if (str == '') then
            return
          end
          if (me[1] == '') then
            me[1] = me[3]:to_string()
          end
          me[1] = me[1] .. str
          local len = utf8_len(me[1]) or str_len(me[1])
          me[4] = max(me[4], len)
        end
    end
    local add_to_curline =
      function(me, str)
        if (str == '') then
          return
        end
        if (me[2] > 0) then
          flush(me)
        end
        add_to_textline(me, str)
      end
    local newline =
      function(me)
        me[2] = me[2] + 1
      end
    local on_clean_line =
      function(me)
        return (me[1] == '') or (me[2] > 0)
      end
    local request_clean_line =
      function(me)
        if not on_clean_line(me) then
          newline(me)
        end
      end
    local request_empty_line =
      function(me)
        request_clean_line(me)
        if (me[2] == 1) then
          newline(me)
        end
      end
    local inc_indent =
      function(me)
        me[3]:inc()
      end
    local dec_indent =
      function(me)
        me[3]:dec()
      end
    local get_text =
      function(me)
        flush(me)
        return me[5]:get_string()
      end
    local get_width =
      function(me)
        return me[4]
      end
    local string_output_class =
      request('!.concepts.streams.output.string')
    local seed
    do
      local utf8_len = utf8.len
      seed =
        function(me)
          local another_me =
            {
              [1] = me[1],
              [2] = me[2],
              [3] = new(me[3]),
              [4] = 0,
              [5] = string_output_class.create(),
            }
          setmetatable(another_me, getmetatable(me))
          return another_me
        end
    end
    local graft
    do
      local max = math.max
      graft =
        function(me, another_me)
          me[1] = another_me[1]
          me[2] = another_me[2]
          me[4] = max(me[4], another_me[4])
          me[5]:write(another_me[5]:get_string())
        end
    end
    local interface
    local create
    do
      local indent = request('!.concepts.indent')
      local min_indent = 0
      local max_indent = 100
      local attach_methods = request('!.table.attach_methods')
      create =
        function(indent_chunk)
          assert_string(indent_chunk)
          local me =
            {
              [1] = '',
              [2] = 0,
              [3] = indent.create(indent_chunk, min_indent, max_indent),
              [4] = 0,
              [5] = string_output_class.create(),
            }
          attach_methods(me, interface)
          return me
        end
    end
    interface =
      {
        create = create,
        add_to_textline = add_to_textline,
        add_to_curline = add_to_curline,
        newline = newline,
        on_clean_line = on_clean_line,
        request_clean_line = request_clean_line,
        request_empty_line = request_empty_line,
        inc_indent = inc_indent,
        dec_indent = dec_indent,
        get_text = get_text,
        get_width = get_width,
        seed = seed,
        graft = graft,
      }
    return interface
  end
package.preload['workshop.concepts.ascii.chars'] =
  function(...)
    local codes = request('codes')
    local str_char = string.char
    chars = { }
    for name, code in pairs(codes) do
      chars[name] = str_char(code)
    end
    return chars
  end
package.preload['workshop.concepts.ascii.codes'] =
  function(...)
    return
      {
        bell = 7,
        backspace = 8,
        tab = 9,
        newline = 10,
        vertical_tab = 11,
        form_feed = 12,
        carriage_return = 13,
        space = 32,
        delete = 127,
        plus = 43,
        minus = 45,
        asterisk = 42,
        slash = 47,
        less_than = 60,
        equals = 61,
        greater_than = 62,
        dot = 46,
        comma = 44,
        colon = 58,
        semicolon = 59,
        single_quote = 39,
        double_quote = 34,
        backtick = 96,
        backslash = 92,
        number_sign = 35,
        question_mark = 63,
        bang = 33,
        percent = 37,
        ampersand = 38,
        dollar_sign = 36,
        at_sign = 64,
        caret = 94,
        underscore = 95,
        pipe = 124,
        tilde = 126,
        opening_paren = 40,
        closing_paren = 41,
        opening_bracket = 91,
        closing_bracket = 93,
        opening_brace = 123,
        closing_brace = 125,
      }
  end
package.preload['workshop.concepts.codec_graphviz.compile'] =
  function(...)
    local stack = { }
    local stack_add =
      function(node)
        stack[#stack + 1] = node
      end
    local stack_get =
      function()
        return stack[#stack]
      end
    local stack_remove =
      function()
        stack[#stack] = nil
      end
    local group_types
    do
      group_types =
        {
          'statement',
          'attr_assignment',
          'attr_shell',
          'graph_shell',
          'chain',
          'node_subgraph',
          'node_id',
        }
      local map_values = request('!.table.map_values')
      group_types = map_values(group_types)
    end
    local add_to_list = request('!.concepts.list.add_item')
    local result = { }
    local group_start =
      function()
        stack_add(result)
        result = { }
      end
    local group_end =
      function()
        local inner_result = result
        result = stack_get()
        stack_remove()
        add_to_list(result, inner_result)
      end
    local merge_attrs = request('merge_attrs')
    local format_settings =
      {
        ['graph_shell'] =
          {
            starter = '{',
            ender = '}',
            separator = { str = ';', glue = true, may_hang = true },
            do_not_wrap = true,
          },
        ['attr_shell'] =
          {
            starter = '[',
            ender = ']',
            separator = { str = ',', glue = true, may_hang = true },
            do_not_wrap = true,
          },
        ['chain'] =
          { separator = { str = '->', glue = false, may_hang = false } },
        ['node_id'] =
          { separator = { str = ':', glue = false, may_hang = false } },
        ['attr_assignment'] =
          { separator = { str = '=', glue = false, may_hang = false } },
      }
    local traverse = request('!.mechs.graph.dfs')
    local format_tree = request('!.concepts.format_tree')
    return
      function(ast, margin)
        merge_attrs(ast)
        local at_visit =
          function(node)
            local node_type = node.type
            if not node_type then
              return
            end
            if group_types[node_type] then
              group_start()
              result.options = format_settings[node_type]
            else
              if (#node == 1) and is_string(node[1]) then
                add_to_list(result, node[1])
              end
            end
          end
        local at_exit
        do
          local tbl_insert = table.insert
          at_exit =
            function(node)
              local node_type = node.type
              if not node_type then
                return
              end
              if not group_types[node_type] then
                return
              end
              group_end()
            end
        end
        stack = { }
        result = { }
        local edge_settings
        do
          local is_directed
          do
            local idx = 1
            if (ast[idx][1] == 'strict') then
              idx = idx + 1
            end
            is_directed = (ast[idx][1] == 'digraph')
          end
          if is_directed then
            edge_str = '->'
          else
            edge_str = '--'
          end
        end
        format_settings['chain'].separator.str = edge_str
        traverse(
          ast, { handle_discovery = at_visit, handle_leave = at_exit }
        )
        return format_tree(result, { margin = margin })
      end
  end
package.preload['workshop.concepts.codec_graphviz.merge_attrs'] =
  function(...)
    local add_to_list = request('!.concepts.list.add_item')
    local tbl_remove = table.remove
    local tbl_insert = table.insert
    local process
    process =
      function(node)
        if (node.type == 'statement') then
          local attrs
          local first_attr_idx
          for idx, subnode in ipairs(node) do
            if (subnode.type == 'attr_shell') then
              first_attr_idx = idx
              break
            end
          end
          if first_attr_idx then
            attrs = { type = 'attr_shell' }
            local idx = first_attr_idx
            while true do
              local subnode = node[idx]
              if not subnode then
                break
              end
              if (subnode.type ~= 'attr_shell') then
                break
              end
              for _, subvalue in ipairs(subnode) do
                add_to_list(attrs, subvalue)
              end
              tbl_remove(node, idx)
            end
            tbl_insert(node, first_attr_idx, attrs)
          end
        end
        for _, subnode in ipairs(node) do
          process(subnode)
        end
      end
    return
      function(ast)
        process(ast)
      end
  end
package.preload['workshop.concepts.codec_graphviz.parse'] =
  function(...)
    local separate_keywords
    do
      local is_keyword = request('syntax.tokens.is_keyword')
      local str_lower = string.lower
      local add_to_list = request('!.concepts.list.add_item')
      separate_keywords =
        function(tokens)
          local result = { }
          for _, in_rec in ipairs(tokens) do
            local in_value = in_rec[1]
            if is_keyword(in_value) then
              add_to_list(
                result, { type = 'keyword', str_lower(in_value) }
              )
            else
              add_to_list(result, { type = in_rec.type, in_value })
            end
          end
          return result
        end
    end
    local parse_syntax
    do
      local really_parse_syntax = request('!.mechs.parser.parse')
      parse_syntax =
        function(input, syntax)
          local is_ok, result = really_parse_syntax(input, syntax)
          if not is_ok then
            return
          end
          return result
        end
    end
    local tokens_syntax = request('syntax.tokens')
    local tokens_accessor = request('syntax.tokens_accessor')
    local syntax = request('syntax.lang')
    return
      function(input)
        local tokens = parse_syntax(input, tokens_syntax)
        if not tokens then
          return
        end
        tokens = separate_keywords(tokens)
        local input_tokens = tokens_accessor.create(tokens)
        return parse_syntax(input_tokens, syntax)
      end
  end
package.preload['workshop.concepts.codec_graphviz.syntax.lang'] =
  function(...)
    local handy = request('!.mechs.processor.handy')
    local opt = handy.opt
    local rep = handy.rep
    local cho = handy.cho
    local list = handy.list
    local tokens_accessor = request('tokens_accessor')
    local id = { name = 'id', tokens_accessor.is_word }
    local kw =
      function(keyword)
        return { name = 'keyword', keyword }
      end
    local graph_shell =
      { name = 'graph_shell', '{', opt(rep('>statement')), '}' }
    local node =
      cho(
        {
          name = 'node_subgraph',
          opt(kw('subgraph'), opt(id)),
          graph_shell,
        },
        { name = 'node_id', id, opt({ ':', id, opt(':', id) }) }
      )
    local attr_assignment = { name = 'attr_assignment', id, '=', id }
    local attr_shell =
      {
        name = 'attr_shell',
        rep('[', opt(rep(attr_assignment, opt(cho(',', ';')))), ']'),
      }
    local chain =
      {
        { name = 'chain', list(node, cho('->', '--')) },
        opt(attr_shell),
      }
    local statement =
      {
        name = 'statement',
        inner_name = 'statement',
        cho(
          attr_assignment,
          { cho(kw('graph'), kw('node'), kw('edge')), attr_shell },
          chain
        ),
        opt(';'),
      }
    local grammar =
      {
        name = 'graphviz',
        opt(kw('strict')),
        cho(kw('graph'), kw('digraph')),
        opt(id),
        graph_shell,
      }
    do
      local link = request('!.mechs.processor.link')
      link(grammar, { statement = statement })
    end
    do
      local optimize = request('!.mechs.processor.optimize')
      optimize(grammar)
    end
    return grammar
  end
package.preload['workshop.concepts.codec_graphviz.syntax.tokens'] =
  function(...)
    local delim = request('tokens.delim')
    local syntel = request('tokens.syntel')
    local word = request('tokens.word')
    local handy = request('!.mechs.processor.handy')
    local cho = handy.cho
    local opt_rep = handy.opt_rep
    return
      {
        delim,
        opt_rep(
          cho({ name = 'syntel', syntel }, { name = 'word', word }),
          delim
        ),
      }
  end
package.preload[
  'workshop.concepts.codec_graphviz.syntax.tokens_accessor'
] =
  function(...)
    local is_word =
      function(me)
        return me:match_type('word')
      end
    local interface
    local create
    do
      local typed_strings_class =
        request('!.concepts.streams.seekable.input.typed_strings')
      local merge = request('!.table.merge')
      local attach_methods = request('!.table.attach_methods')
      create =
        function(tokens)
          local me = typed_strings_class.create(tokens)
          local base_interface = getmetatable(me).__index
          merge(interface, base_interface)
          attach_methods(me, interface)
          return me
        end
    end
    interface = { create = create, is_word = is_word }
    return interface
  end
package.preload['workshop.concepts.codec_graphviz.syntax.tokens.delim'] =
  function(...)
    local match_regexp = request('!.mechs.parser.handy').match_regexp
    local handy = request('!.mechs.processor.handy')
    local cho = handy.cho
    local opt_rep = handy.opt_rep
    local space = match_regexp('[ \009\010\013]+')
    local comment =
      cho(
        match_regexp('\047\047\091\094\010\013\093\042'),
        match_regexp('#[^\010\013]*'),
        match_regexp('/%*.-%*/')
      )
    return opt_rep(cho(space, comment))
  end
package.preload[
  'workshop.concepts.codec_graphviz.syntax.tokens.is_keyword'
] =
  function(...)
    local is_keyword
    do
      local keywords = request('keywords')
      local map_values = request('!.table.map_values')
      is_keyword = map_values(keywords)
    end
    local str_lower = string.lower
    return
      function(str)
        return is_keyword[str_lower(str)]
      end
  end
package.preload[
  'workshop.concepts.codec_graphviz.syntax.tokens.keywords'
] =
  function(...)
    return { 'strict', 'digraph', 'graph', 'subgraph', 'edge', 'node' }
  end
package.preload['workshop.concepts.codec_graphviz.syntax.tokens.syntel'] =
  function(...)
    local charset = request('!.lua.regexp.charset')
    local match_regexp = request('!.mechs.parser.handy').match_regexp
    local cho = request('!.mechs.processor.handy').cho
    return
      cho(
        '->',
        '--',
        match_regexp(
          charset({ '{', '}', '[', ']', ';', '=', ',', ':' })
        )
      )
  end
package.preload['workshop.concepts.codec_graphviz.syntax.tokens.word'] =
  function(...)
    local handy = request('!.mechs.processor.handy')
    local opt = handy.opt
    local opt_rep = handy.opt_rep
    local cho = handy.cho
    local match_regexp = request('!.mechs.parser.handy').match_regexp
    local int_10 = match_regexp('%d+')
    return
      cho(
        match_regexp('[_A-Za-z€-ÿ][_A-Za-z€-ÿ0-9]*'),
        {
          opt('-'),
          cho({ '.', int_10 }, { int_10, opt('.', opt(int_10)) }),
        },
        {
          '"',
          opt_rep(cho(match_regexp([[[^\"]+]]), match_regexp([[\.]]))),
          '"',
        },
        match_regexp('%b<>')
      )
  end
package.preload['workshop.concepts.list.add_item'] =
  function(...)
    local tbl_insert = table.insert
    return
      function(OurList, item)
        tbl_insert(OurList, item)
      end
  end
package.preload['workshop.concepts.list.to_string'] =
  function(...)
    local tbl_concat = table.concat
    return
      function(list, separator_str)
        assert_table(list)
        separator_str = separator_str or ''
        assert_string(separator_str)
        return tbl_concat(list, separator_str)
      end
  end
package.preload['workshop.concepts.lua.number_type_names'] =
  function(...)
    return { 'integer', 'float' }
  end
package.preload['workshop.concepts.lua.type_names'] =
  function(...)
    return
      {
        'nil',
        'boolean',
        'number',
        'string',
        'function',
        'thread',
        'userdata',
        'table',
      }
  end
package.preload['workshop.concepts.streams.output.string'] =
  function(...)
    local write
    do
      local add_to = request('!.concepts.list.add_item')
      write =
        function(me, data_str)
          assert_string(data_str)
          add_to(me, data_str)
        end
    end
    local get_string
    do
      local list_to_string = request('!.concepts.list.to_string')
      get_string =
        function(me)
          return list_to_string(me)
        end
    end
    local interface
    local create
    do
      local attach_methods = request('!.table.attach_methods')
      create =
        function()
          local me = { }
          attach_methods(me, interface)
          return me
        end
    end
    interface =
      { create = create, write = write, get_string = get_string }
    return interface
  end
package.preload['workshop.concepts.streams.seekable.input'] =
  function(...)
    local get_segment =
      function(me, seg)
        local init_pos = me:get_position()
        me:set_position(seg[1])
        local result = me:read(seg[2])
        me:set_position(init_pos)
        return result
      end
    return { get_segment = get_segment }
  end
package.preload['workshop.concepts.streams.seekable.input.string'] =
  function(...)
    local get_position =
      function(me)
        return me[1]
      end
    local set_position
    do
      local constrain = request('!.number.constrain')
      set_position =
        function(me, new_position)
          me[1] = constrain(new_position, 1, #me[2] + 1)
        end
    end
    local get_length =
      function(me)
        return #me[2]
      end
    local str_sub = string.sub
    local read =
      function(me, num_slots)
        local pos = me[1]
        local result = str_sub(me[2], pos, pos + num_slots - 1)
        if (#result == num_slots) then
          me[1] = pos + #result
          return result
        end
      end
    local match_string =
      function(me, str)
        local pos = me[1]
        local segment = str_sub(me[2], pos, pos + #str - 1)
        if (segment == str) then
          me[1] = pos + #str
          return true
        end
      end
    local match_regexp
    do
      local str_find = string.find
      match_regexp =
        function(me, pattern)
          local start, finish, capture = str_find(me[2], pattern, me[1])
          if start then
            me[1] = finish + 1
            capture = capture or str_sub(me[2], start, finish)
            return capture
          end
        end
    end
    local interface
    local create
    do
      local attach_methods = request('!.table.attach_methods')
      create =
        function(str)
          local me = { 1, str }
          attach_methods(me, interface)
          return me
        end
    end
    interface =
      {
        create = create,
        get_position = get_position,
        set_position = set_position,
        read = read,
        get_length = get_length,
        match_string = match_string,
        match_regexp = match_regexp,
      }
    local merge = request('!.table.merge')
    local common_input = request('^.input')
    merge(interface, common_input)
    return interface
  end
package.preload[
  'workshop.concepts.streams.seekable.input.typed_strings'
] =
  function(...)
    local get_position =
      function(me)
        return me[1]
      end
    local set_position =
      function(me, new_position)
        me[1] = new_position
      end
    local get_sequence =
      function(me)
        return me[2]
      end
    local read =
      function(me, num_slots)
        if (num_slots ~= 1) then
          return
        end
        local rec = me[2][me[1]]
        if not rec then
          return
        end
        local result = rec[1]
        me[1] = me[1] + 1
        return result
      end
    local match_type =
      function(me, type)
        local rec = me[2][me[1]]
        if not rec then
          return
        end
        if (rec.type == type) then
          me[1] = me[1] + 1
          return true
        end
      end
    local match_string =
      function(me, str)
        local rec = me[2][me[1]]
        if not rec then
          return
        end
        if (rec[1] == str) then
          me[1] = me[1] + 1
          return true
        end
      end
    local interface
    local create
    do
      local attach_methods = request('!.table.attach_methods')
      create =
        function(list)
          local me = { 1, list }
          attach_methods(me, interface)
          return me
        end
    end
    interface =
      {
        create = create,
        get_position = get_position,
        set_position = set_position,
        read = read,
        match_type = match_type,
        match_string = match_string,
        get_sequence = get_sequence,
      }
    local merge = request('!.table.merge')
    local common_input = request('^.input')
    merge(interface, common_input)
    return interface
  end
package.preload['workshop.concepts.streams.seekable.output.sequence'] =
  function(...)
    local set_position =
      function(me, idx)
        me[1] = idx
        for i = #me[2], me[1], -1 do
          me[2][i] = nil
        end
      end
    local get_position =
      function(me)
        return me[1]
      end
    local write =
      function(me, item)
        me[2][me[1]] = item
        me[1] = me[1] + 1
      end
    local get_values =
      function(me)
        return me[2]
      end
    local interface
    local create
    do
      local attach_methods = request('!.table.attach_methods')
      create =
        function()
          local me = { 1, { } }
          attach_methods(me, interface)
          return me
        end
    end
    interface =
      {
        create = create,
        get_position = get_position,
        set_position = set_position,
        write = write,
        get_values = get_values,
      }
    return interface
  end
package.preload['workshop.convert.graphviz_from_str'] =
  function(...)
    local string_input_stream =
      request('!.concepts.streams.seekable.input.string')
    local graphviz_parse = request('!.concepts.codec_graphviz.parse')
    return
      function(str)
        return graphviz_parse(string_input_stream.create(str))
      end
  end
package.preload['workshop.convert.graphviz_to_str'] =
  function(...)
    local compile = request('!.concepts.codec_graphviz.compile')
    return
      function(ast, margin)
        return compile(ast, margin)
      end
  end
package.preload['workshop.lua.regexp.charset'] =
  function(...)
    local list_to_str = request('!.concepts.list.to_string')
    local defuse = request('!.lua.regexp.quote')
    local to_charset = request('to_charset')
    return
      function(chars)
        return to_charset(defuse(list_to_str(chars)))
      end
  end
package.preload['workshop.lua.regexp.magic_charset'] =
  function(...)
    local defused_magic_chars_str
    do
      local ascii = request('!.concepts.ascii.chars')
      local magic_chars =
        {
          ascii.caret,
          ascii.dollar_sign,
          ascii.percent,
          ascii.dot,
          ascii.question_mark,
          ascii.asterisk,
          ascii.plus,
          ascii.minus,
          ascii.opening_paren,
          ascii.closing_paren,
          ascii.opening_bracket,
          ascii.closing_bracket,
        }
      local list_to_str = request('!.concepts.list.to_string')
      local str_gsub = string.gsub
      defused_magic_chars_str =
        str_gsub(list_to_str(magic_chars), '.', '%%%0')
    end
    local to_charset = request('to_charset')
    return to_charset(defused_magic_chars_str)
  end
package.preload['workshop.lua.regexp.quote'] =
  function(...)
    local magic_charset = request('magic_charset')
    local str_gsub = string.gsub
    return
      function(str)
        return str_gsub(str, magic_charset, '%%%0')
      end
  end
package.preload['workshop.lua.regexp.to_charset'] =
  function(...)
    return
      function(str)
        return '[' .. str .. ']'
      end
  end
package.preload['workshop.mechs.processor'] =
  function(...)
    local match = request('processor.match')
    local interface
    local create
    do
      local attach_methods = request('!.table.attach_methods')
      create =
        function(input, output, on_match)
          assert_table(input)
          assert_table(output)
          assert_function(on_match)
          local me = { input, output, on_match }
          attach_methods(me, interface)
          return me
        end
    end
    interface = { create = create, match = match }
    return interface
  end
package.preload['workshop.mechs.geometry.1d.segments.is_inside'] =
  function(...)
    return
      function(seg_outer, seg_inner)
        return
          (seg_inner[1] >= seg_outer[1]) and
          (seg_inner[1] + seg_inner[2] <= seg_outer[1] + seg_outer[2])
      end
  end
package.preload['workshop.mechs.graph.assembly_order'] =
  function(...)
    local dfs = request('dfs')
    local add_to_list = request('!.concepts.list.add_item')
    return
      function(graph, options)
        local assembly_order_seq = { }
        local handle_leave =
          function(node)
            add_to_list(assembly_order_seq, node)
          end
        options = options or { }
        options.handle_leave = handle_leave
        local node_recs = dfs(graph, options)
        return node_recs, assembly_order_seq
      end
  end
package.preload['workshop.mechs.graph.dfs'] =
  function(...)
    local dfs_class = request('dfs.interface')
    return
      function(graph, options)
        local dfs = new(dfs_class, options)
        dfs:run(graph)
        return dfs.nodes_status
      end
  end
package.preload['workshop.mechs.graph.dfs.dfs'] =
  function(...)
    return
      function(me, graph)
        me.nodes_status = { }
        local handle_discovery = me.handle_discovery
        local handle_leave = me.handle_leave
        local nodes_status = me.nodes_status
        local get_children = me.get_children
        local init_node_rec =
          function(node)
            nodes_status[node] = nodes_status[node] or { node = node }
          end
        local time = 0
        local dfs_visit
        local process =
          function(parent, parent_key, node, depth)
            init_node_rec(node)
            local node_rec = nodes_status[node]
            node_rec.refs = node_rec.refs or { }
            node_rec.refs[parent] = node_rec.refs[parent] or { }
            node_rec.refs[parent][parent_key] = true
            if not node_rec.color then
              node_rec.parent = parent
              node_rec.parent_key = parent_key
              dfs_visit(node, depth + 1)
            elseif (node_rec.color == 'gray') then
              node_rec.part_of_cycle = true
              nodes_status[parent].part_of_cycle = true
            end
          end
        dfs_visit =
          function(node, depth)
            time = time + 1
            local node_rec = nodes_status[node]
            node_rec.discovery_time = time
            node_rec.color = 'gray'
            handle_discovery(node, node_rec, depth)
            for _, child in ipairs(me:get_children(node)) do
              process(node, child.key, child.value, depth)
            end
            time = time + 1
            node_rec.color = 'black'
            node_rec.finish_time = time
            handle_leave(node, node_rec, depth)
          end
        init_node_rec(graph)
        dfs_visit(graph, 0)
      end
  end
package.preload['workshop.mechs.graph.dfs.get_children'] =
  function(...)
    local get_key_vals = request('!.table.get_key_vals')
    local add_to_list = request('!.concepts.list.add_item')
    local compare_keys = request('!.table.ordered_pass.compare_keys')
    local tbl_sort = table.sort
    return
      function(me, node)
        local also_visit_keys = me.also_visit_keys
        local key_vals = get_key_vals(node)
        local result = { }
        for _, rec in ipairs(key_vals) do
          if is_table(rec.value) then
            add_to_list(result, rec)
          end
          if also_visit_keys and is_table(rec.key) then
            add_to_list(result, { key = rec.key, value = rec.key })
          end
        end
        tbl_sort(result, compare_keys)
        return result
      end
  end
package.preload['workshop.mechs.graph.dfs.interface'] =
  function(...)
    local empty_func =
      function()
      end
    return
      {
        get_children = request('get_children'),
        handle_discovery = empty_func,
        handle_leave = empty_func,
        also_visit_keys = false,
        table_iterator = request('!.table.ordered_pass'),
        run = request('dfs'),
        nodes_status = { },
      }
  end
package.preload['workshop.mechs.parser.fold'] =
  function(...)
    local is_inside = request('!.mechs.geometry.1d.segments.is_inside')
    local add_to_list = request('!.concepts.list.add_item')
    return
      function(struc)
        if (#struc >= 2) then
          local src_idx = 2
          local dest_idx = 1
          local result = { struc[1] }
          repeat
            if
              not is_inside(struc[src_idx].seg, result[dest_idx].seg)
            then
              dest_idx = dest_idx + 1
              result[dest_idx] = struc[src_idx]
            else
              local start_idx = dest_idx
              repeat
                start_idx = start_idx - 1
              until
                not result[start_idx] or
                not is_inside(struc[src_idx].seg, result[start_idx].seg)
              start_idx = start_idx + 1
              local dest_table =
                { type = struc[src_idx].type, seg = struc[src_idx].seg }
              local copy_idx = start_idx
              for i = start_idx, dest_idx do
                add_to_list(dest_table, result[i])
              end
              result[start_idx] = dest_table
              dest_idx = start_idx
            end
            src_idx = src_idx + 1
          until (src_idx > #struc)
          dest_idx = dest_idx + 1
          while result[dest_idx] do
            result[dest_idx] = nil
            dest_idx = dest_idx + 1
          end
          struc = result
        end
        if (#struc == 1) then
          struc = struc[1]
        end
        return struc
      end
  end
package.preload['workshop.mechs.parser.handy'] =
  function(...)
    local spawn_match_function
    do
      local start_regexp = '^'
      local starts_with = request('!.string.starts_with')
      spawn_match_function =
        function(pattern)
          assert_string(pattern)
          assert(pattern ~= '')
          if not starts_with(pattern, start_regexp) then
            pattern = start_regexp .. pattern
          end
          return
            function(stream)
              return stream:match_regexp(pattern)
            end
        end
    end
    local any_char =
      function(stream)
        return stream:block_read(1)
      end
    return { match_regexp = spawn_match_function, any_char = any_char }
  end
package.preload['workshop.mechs.parser.parse'] =
  function(...)
    local output_seq =
      request('!.concepts.streams.seekable.output.sequence')
    local data_processor = request('!.mechs.processor')
    local on_match =
      function(input, output, name, init_pos)
        local len = input:get_position() - init_pos
        if (len == 0) then
          return
        end
        output:write({ type = name, seg = { init_pos, len } })
      end
    local fold = request('fold')
    local populate = request('populate')
    return
      function(input, grammar)
        assert_table(input)
        assert(
          is_table(grammar) or
          is_string(grammar) or
          is_function(grammar)
        )
        local output = output_seq.create()
        local processor = data_processor.create(input, output, on_match)
        local is_parsed = processor:match(grammar)
        local data = fold(output:get_values())
        populate(data, input)
        return is_parsed, data
      end
  end
package.preload['workshop.mechs.parser.populate'] =
  function(...)
    return
      function(node, input)
        local populate_leaves
        populate_leaves =
          function(node)
            if not is_table(node) then
              return
            end
            if (#node == 0) then
              if node.seg then
                node[1] = input:get_segment(node.seg)
              end
            else
              for _, subnode in ipairs(node) do
                populate_leaves(subnode)
              end
            end
          end
        local strip_segments
        strip_segments =
          function(node)
            if not is_table(node) then
              return
            end
            node.seg = nil
            for _, subnode in ipairs(node) do
              strip_segments(subnode)
            end
          end
        populate_leaves(node)
        strip_segments(node)
      end
  end
package.preload['workshop.mechs.processor.handy'] =
  function(...)
    local cho =
      function(...)
        return { mode_choice = true, ... }
      end
    local rep =
      function(...)
        return { f_rep = true, ... }
      end
    local opt =
      function(...)
        return { op = 'opt', ... }
      end
    local is_not =
      function(...)
        return { op = 'neg', ... }
      end
    local opt_rep =
      function(...)
        return { op = 'opt', f_rep = true, ... }
      end
    local list =
      function(...)
        local body = { ... }
        assert(#body >= 2)
        local delimiter = body[#body]
        body[#body] = nil
        return { body, opt_rep(delimiter, body) }
      end
    local interleave
    do
      local tbl_insert = table.insert
      interleave =
        function(t, delimiter)
          assert_table(t)
          for i = #t, 2, -1 do
            tab_insert(t, i, delimiter)
          end
          return t
        end
    end
    return
      {
        cho = cho,
        rep = rep,
        opt = opt,
        is_not = is_not,
        opt_rep = opt_rep,
        list = list,
        interleave = interleave,
      }
  end
package.preload['workshop.mechs.processor.link'] =
  function(...)
    local get_ref_name
    do
      local ref_pattern = '^%>(%a[%a%d_]*)$'
      local str_match = string.match
      get_ref_name =
        function(val)
          if not is_string(val) then
            return
          end
          return str_match(val, ref_pattern)
        end
    end
    local is_consumer =
      function(node)
        for _, val in ipairs(node) do
          if get_ref_name(val) then
            return true
          end
        end
      end
    local resolve_links =
      function(node, producers)
        for idx, val in ipairs(node) do
          local ref_name = get_ref_name(val)
          if not ref_name then
            goto next
          end
          local producer = producers[ref_name]
          if not producer then
            error('No producer for name [' .. ref_name .. '].')
          end
          node[idx] = producer
          ::next::
        end
      end
    local pass_graph = request('!.mechs.graph.dfs')
    return
      function(tree, producers)
        local producers = producers or { }
        local consumers = { }
        local handle_discovery =
          function(node)
            if is_string(node.inner_name) then
              producers[node.inner_name] = node
            end
            if is_consumer(node) then
              consumers[node] = true
            end
          end
        pass_graph(tree, { handle_discovery = handle_discovery })
        for consumer in pairs(consumers) do
          resolve_links(consumer, producers)
        end
      end
  end
package.preload['workshop.mechs.processor.match'] =
  function(...)
    local match
    match =
      function(me, rule)
        local rule_type = type(rule)
        if (rule_type == 'string') then
          return me[1]:match_string(rule)
        elseif (rule_type == 'function') then
          return rule(me[1], me[2])
        elseif (rule_type == 'table') then
          local op_neg = (rule.op == 'neg')
          local op_opt = (rule.op == 'opt')
          local f_rep = rule.f_rep
          if f_rep and op_neg then
            f_rep = nil
          end
          local rule_name = rule.name
          local result
          local repeat_result
          local mode_choice = rule.mode_choice
          local mode_seq = not mode_choice
          ::restart::
          local round_in_stream_pos = me[1]:get_position()
          local round_out_stream_pos = me[2]:get_position()
          if mode_seq then
            result = true
            for i = 1, #rule do
              if not match(me, rule[i]) then
                result = false
                break
              end
            end
          else
            result = false
            for i = 1, #rule do
              if match(me, rule[i]) then
                result = true
                break
              end
            end
          end
          if not result then
            me[1]:set_position(round_in_stream_pos)
            me[2]:set_position(round_out_stream_pos)
          elseif rule_name then
            me[3](me[1], me[2], rule_name, round_in_stream_pos)
          end
          if f_rep then
            if result then
              repeat_result = true
              goto restart
            else
              result = repeat_result
            end
          end
          if op_opt then
            result = true
          elseif op_neg then
            result = not result
          end
          return result
        end
      end
    return match
  end
package.preload['workshop.mechs.processor.optimize'] =
  function(...)
    local assembly_order = request('!.mechs.graph.assembly_order')
    local get_num_refs =
      function(node_rec)
        local result = 0
        if node_rec.refs then
          for parent, parent_keys in pairs(node_rec.refs) do
            for field in pairs(parent_keys) do
              result = result + 1
            end
          end
        end
        return result
      end
    local get_first_parent =
      function(node_rec)
        local parent, child_key
        if node_rec.refs then
          parent, child_key = next(node_rec.refs)
          child_key = next(child_key)
        end
        return parent, child_key
      end
    local not_both =
      function(a, b)
        return not (a and b)
      end
    local modes_are_compatible =
      function(mode_a, mode_b)
        return (not mode_a and not mode_b) or (mode_a == mode_b)
      end
    local tbl_remove = table.remove
    local tbl_insert = table.insert
    return
      function(grammar)
        local embed =
          function(parent, child_key, node)
            parent.name = parent.name or node.name
            parent.op = parent.op or node.op
            parent.f_rep = parent.f_rep or node.f_rep
            tbl_remove(parent, child_key)
            for j = #node, 1, -1 do
              tbl_insert(parent, child_key, node[j])
            end
          end
        ::restart::
        local node_recs, node_order =
          assembly_order(grammar, { table_iterator = pairs })
        for i = 1, #node_order do
          local node = node_order[i]
          if (#node > 0) then
            local node_rec = node_recs[node]
            if (get_num_refs(node_rec) <= 1) then
              local parent, child_key = get_first_parent(node_rec)
              if parent then
                if
                  (#parent == 1) and
                  not_both(parent.name, node.name) and
                  modes_are_compatible(
                    parent.mode_choice, node.mode_choice
                  ) and
                  (
                    (not parent.op) or
                    (not node.op) or
                    ((parent.op == 'opt') and (node.op == 'opt'))
                  )
                then
                  embed(parent, child_key, node)
                elseif
                  not node.name and
                  modes_are_compatible(
                    parent.mode_choice, node.mode_choice
                  ) and
                  (not parent.f_rep and not node.f_rep) and
                  (not parent.op and not node.op)
                then
                  embed(parent, child_key, node)
                  goto restart
                end
              end
            end
          end
        end
      end
  end
package.preload['workshop.number.constrain'] =
  function(...)
    return
      function(num, min, max)
        if (num < min) then
          return min
        end
        if (num > max) then
          return max
        end
        return num
      end
  end
package.preload['workshop.string.starts_with'] =
  function(...)
    local str_sub = string.sub
    return
      function(base_str, prefix_str)
        return (str_sub(base_str, 1, #prefix_str) == prefix_str)
      end
  end
package.preload['workshop.string.trim_tail'] =
  function(...)
    local str_sub = string.sub
    local space = request('!.concepts.ascii.chars').space
    return
      function(str)
        local read_pos = #str
        while (str_sub(str, read_pos, read_pos) == space) do
          read_pos = read_pos - 1
        end
        return str_sub(str, 1, read_pos)
      end
  end
package.preload['workshop.system.install_assert_functions'] =
  function(...)
    local spawn_assert_func
    do
      local str_format = string.format
      spawn_assert_func =
        function(type_name)
          local checker = _G['is_' .. type_name]
          assert(checker)
          return
            function(val)
              if not checker(val) then
                local err_msg =
                  str_format('assert_%s(%s)', type_name, tostring(val))
                error(err_msg)
              end
            end
        end
    end
    local type_names = request('!.concepts.lua.type_names')
    local number_type_names =
      request('!.concepts.lua.number_type_names')
    local install_assert_funcs =
      function()
        for _, type_name in ipairs(type_names) do
          _G['assert_' .. type_name] = spawn_assert_func(type_name)
        end
        for _, number_type_name in ipairs(number_type_names) do
          _G['assert_' .. number_type_name] =
            spawn_assert_func(number_type_name)
        end
      end
    return install_assert_funcs
  end
package.preload['workshop.system.install_is_functions'] =
  function(...)
    local type_is =
      function(type_name)
        return
          function(val)
            return (type(val) == type_name)
          end
      end
    local number_is
    do
      local math_type = math.type
      number_is =
        function(type_name)
          return
            function(val)
              if not is_number(val) then
                return false
              end
              return (math_type(val) == type_name)
            end
        end
    end
    local type_names = request('!.concepts.lua.type_names')
    local number_type_names =
      request('!.concepts.lua.number_type_names')
    return
      function()
        for _, type_name in ipairs(type_names) do
          _G['is_' .. type_name] = type_is(type_name)
        end
        for _, number_type_name in ipairs(number_type_names) do
          _G['is_' .. number_type_name] = number_is(number_type_name)
        end
      end
  end
package.preload['workshop.table.apply_table'] =
  function(...)
    local replace_str = 'replace'
    local remove_str = 'remove'
    local assert_rule =
      function(rule)
        local action = rule[3]
        if
          is_boolean(rule[1]) and
          is_boolean(rule[2]) and
          ((action == replace_str) or (action == remove_str))
        then
          return
        end
        error('Unsupported rule.')
      end
    local apply_table
    apply_table =
      function(a, b, rule)
        local keys = { }
        do
          for a_key in pairs(a) do
            keys[a_key] = true
          end
          for b_key in pairs(b) do
            keys[b_key] = true
          end
        end
        for key in pairs(keys) do
          local a_key = a[key]
          local b_key = b[key]
          if is_table(a_key) and is_table(b_key) then
            apply_table(a_key, b_key, rule)
          else
            local has_a = not is_nil(a_key)
            local has_b = not is_nil(b_key)
            local action
            if (rule[1] == has_a) and (rule[2] == has_b) then
              action = rule[3]
            end
            if (action == replace_str) then
              a[key] = b[key]
            elseif (action == remove_str) then
              a[key] = nil
            end
          end
        end
      end
    return
      function(a, b, rule)
        assert_table(a)
        assert_table(b)
        assert_table(rule)
        assert_rule(rule)
        apply_table(a, b, rule)
      end
  end
package.preload['workshop.table.attach_methods'] =
  function(...)
    return
      function(me, methods)
        setmetatable(me, { __index = methods })
      end
  end
package.preload['workshop.table.clone'] =
  function(...)
    return
      function(node)
        local clone
        do
          local cloned = { }
          clone =
            function(node)
              if (type(node) ~= 'table') then
                return node
              end
              if cloned[node] then
                return cloned[node]
              end
              local result = { }
              cloned[node] = result
              for key, value in pairs(node) do
                result[clone(key)] = clone(value)
              end
              setmetatable(result, getmetatable(node))
              return result
            end
        end
        return clone(node)
      end
  end
package.preload['workshop.table.get_key_vals'] =
  function(...)
    local add_to_list = request('!.concepts.list.add_item')
    return
      function(table)
        assert_table(table)
        local key_vals = { }
        for key, value in pairs(table) do
          add_to_list(key_vals, { key = key, value = value })
        end
        return key_vals
      end
  end
package.preload['workshop.table.map_values'] =
  function(...)
    return
      function(table)
        assert_table(table)
        local map = { }
        for _, value in pairs(table) do
          map[value] = true
        end
        return map
      end
  end
package.preload['workshop.table.merge'] =
  function(...)
    local rule = { false, true, 'replace' }
    local apply_table = request('apply_table')
    return
      function(result, additions)
        apply_table(result, additions, rule)
      end
  end
package.preload['workshop.table.new'] =
  function(...)
    local clone = request('clone')
    local patch = request('patch')
    return
      function(base, overrides)
        assert_table(base)
        local result = clone(base)
        if overrides then
          patch(result, overrides)
        end
        return result
      end
  end
package.preload['workshop.table.ordered_pass'] =
  function(...)
    local keys_comparator = request('ordered_pass.compare_keys')
    local get_key_vals = request('get_key_vals')
    local tbl_sort = table.sort
    return
      function(table, comparator)
        assert_table(table)
        comparator = comparator or keys_comparator
        assert_function(comparator)
        local key_vals = get_key_vals(table)
        tbl_sort(key_vals, comparator)
        local i = 0
        local get_next =
          function()
            i = i + 1
            local rec = key_vals[i]
            if not rec then
              return
            end
            return rec.key, rec.value
          end
        return get_next, table
      end
  end
package.preload['workshop.table.patch'] =
  function(...)
    local rule = { true, true, 'replace' }
    local apply_table = request('apply_table')
    return
      function(result, patch)
        apply_table(result, patch, rule)
      end
  end
package.preload['workshop.table.ordered_pass.compare_keys'] =
  function(...)
    local compare_values = request('compare_values')
    return
      function(a, b)
        return compare_values(a.key, b.key)
      end
  end
package.preload['workshop.table.ordered_pass.compare_values'] =
  function(...)
    local type_rank = { ['string'] = 1, ['number'] = 2 }
    local rank_other = 3
    local is_comparable_type = { ['string'] = true, ['number'] = true }
    return
      function(a, b)
        local type_a = type(a)
        local rank_a = type_rank[type_a] or rank_other
        local type_b = type(b)
        local rank_b = type_rank[type_b] or rank_other
        if (rank_a ~= rank_b) then
          return (rank_a < rank_b)
        end
        if
          is_comparable_type[type_a] and is_comparable_type[type_b]
        then
          return (a < b)
        end
        return (tostring(a) < tostring(b))
      end
  end
return require('reformat_graphviz')
