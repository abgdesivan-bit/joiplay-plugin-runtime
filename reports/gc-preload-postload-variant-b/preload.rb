# Variant B preload: postpone automatic GC re-enabling until the first Graphics.update.
# ASCII only for compatibility with the embedded Ruby 1.9 runtime.

module GameGC
  LOGNAME = "game_gc_log.txt"
  HEARTBEAT_FRAMES = 1800

  @gc_off = false
  @frames = 0

  def self.gc_off?
    @gc_off
  end

  def self.count
    GC.respond_to?(:count) ? GC.count : -1
  rescue Exception
    -1
  end

  def self.log(msg)
    line = "#{Time.now.strftime('%H:%M:%S')} gc_count=#{count} #{msg}\n"
    begin
      File.open(LOGNAME, "a") { |f| f.write(line) }
    rescue Exception
    end
    begin
      $stderr.write(line)
    rescue Exception
    end
  end

  def self.disable(why)
    r = GC.disable
    @gc_off = true
    log("GC.disable (#{why}) returned #{r.inspect}")
  end

  def self.enable(why)
    return unless @gc_off
    before = count
    r = GC.enable
    @gc_off = false
    log("GC.enable (#{why}) returned #{r.inspect}, count_before=#{before}")
  end

  def self.heartbeat
    @frames += 1
    return unless @frames % HEARTBEAT_FRAMES == 0
    extra = ""
    begin
      if GC.respond_to?(:stat)
        st = GC.stat
        extra = " heap_used=#{st[:heap_used]} heap_length=#{st[:heap_length]}"
      end
    rescue Exception
    end
    log("heartbeat frames=#{@frames}#{extra}")
  end
end

begin
  GameGC.log("preload start")
  GameGC.disable("preload")
rescue Exception => e
  GameGC.log("preload error #{e.class}") rescue nil
end

# Failsafe: re-enable GC on the first Graphics.update.
# If this hook cannot be installed, do not continue a long test session.
begin
  class << Graphics
    alias_method :game_gc_original_update, :update
    def update(*args)
      GameGC.enable("failsafe Graphics.update") if GameGC.gc_off?
      GameGC.heartbeat
      game_gc_original_update(*args)
    end
  end
  GameGC.log("failsafe installed on Graphics.update")
rescue Exception => e
  GameGC.log("failsafe NOT installed #{e.class}") rescue nil
end
