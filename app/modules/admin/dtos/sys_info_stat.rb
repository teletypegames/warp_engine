module WarpEngine
  module Admin
    # A number on the catalog strip of the SysInfo admin page: its +label+, the +value+ and a +detail+ line.
    class SysInfoStat < Struct.new(:label, :value, :detail, keyword_init: true)
    end
  end
end
