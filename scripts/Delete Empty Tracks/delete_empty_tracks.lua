-- Delete empty tracks (tracks without any items)
-- This script removes all tracks that have no items on them

local function countItemsOnTrack(track)
  local itemCount = reaper.CountTrackMediaItems(track)
  return itemCount
end

local function deleteEmptyTracks()
  -- Start from the end to avoid index shifting issues
  local trackCount = reaper.CountTracks(0)
  
  local deletedCount = 0
  
  -- Process tracks from end to beginning
  for i = trackCount - 1, 0, -1 do
    local track = reaper.GetTrack(0, i)
    
    if track then
      local itemCount = countItemsOnTrack(track)
      
      -- If track has no items, delete it
      if itemCount == 0 then
        reaper.DeleteTrack(track)
        deletedCount = deletedCount + 1
      end
    end
  end
  
  -- Show message with results
  reaper.ShowMessageBox(
    "Удалено пустых треков: " .. deletedCount,
    "Delete Empty Tracks",
    0
  )
end

-- Main execution
reaper.Undo_BeginBlock()
deleteEmptyTracks()
reaper.Undo_EndBlock("Delete empty tracks", -1)
