# Variant B postload: keep GC disabled until the first Graphics.update hook.
begin
  if defined?(GameGC)
    GameGC.log("postload reached; GC intentionally left disabled")
  else
    $stderr.write("postload: GameGC is not defined; preload.rb did not run\n") rescue nil
  end
rescue Exception => e
  begin
    GameGC.log("postload error #{e.class}")
  rescue Exception
    begin
      $stderr.write("postload error #{e.class}\n")
    rescue Exception
    end
  end
end
