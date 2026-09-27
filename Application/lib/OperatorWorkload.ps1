# Read-only operator workload summary. This file never mutates learning state,
# starts an agent turn, or changes governed-learning records.
function Get-StreetOperatorWorkloadStatus {
    param(
        [Parameter(Mandatory=$true)]$Paths,
        [Parameter(Mandatory=$true)]$State,
        [AllowEmptyString()][string]$StreetWorkspace=''
    )

    $managedLearnerProduced=0;$soloWebProduced=0;$totalWebProduced=0
    $soloJudgeReviewed=0;$soloJudgeWaiting=0;$soloManagerReviewed=0;$soloManagerWaiting=0
    try{$managedLearnerProduced=[int]$State.documentSectionCount+[int]$State.webCycleCount}catch{}

    # Learner-only web reports do not increment the managed controller's
    # webCycleCount. They are durably queued in the Street-only review backlog.
    # Count both rows that are still street-only and rows later promoted into the
    # archive: promoted rows retain sourceRunId, which is the durable provenance
    # marker distinguishing them from historical archive imports.
    try{
        if(-not [string]::IsNullOrWhiteSpace([string]$StreetWorkspace) -and
           (Get-Command Get-StreetLegacyReviewPaths -CommandType Function -ErrorAction SilentlyContinue) -and
           (Get-Command Read-StreetLegacyReviewState -CommandType Function -ErrorAction SilentlyContinue)){
            $reviewPaths=Get-StreetLegacyReviewPaths -StreetWorkspace $StreetWorkspace
            if($null -ne $reviewPaths -and (Test-Path -LiteralPath ([string]$reviewPaths.State) -PathType Leaf)){
                $reviewState=Read-StreetLegacyReviewState -Paths $reviewPaths
                $soloRows=New-Object 'System.Collections.Generic.List[object]'
                foreach($row in @($reviewState.entries)){
                    $sourceKind='';if($null -ne $row.PSObject.Properties['sourceKind']){$sourceKind=[string]$row.sourceKind}
                    $sourceRunId='';if($null -ne $row.PSObject.Properties['sourceRunId']){$sourceRunId=[string]$row.sourceRunId}
                    $isSolo=($sourceKind -ieq 'street-only-web' -or -not [string]::IsNullOrWhiteSpace($sourceRunId))
                    if(-not $isSolo){continue}
                    $soloRows.Add($row)
                }
                $soloWebProduced=$soloRows.Count
                foreach($row in $soloRows.ToArray()){
                    $louisStatus='';if($null -ne $row.PSObject.Properties['louisStatus']){$louisStatus=[string]$row.louisStatus}
                    $caineStatus='';if($null -ne $row.PSObject.Properties['caineStatus']){$caineStatus=[string]$row.caineStatus}
                    $sourceActive=$true;if($null -ne $row.PSObject.Properties['sourceActive']){$sourceActive=[bool]$row.sourceActive}
                    $sourceQuarantined=$false;if($null -ne $row.PSObject.Properties['sourceQuarantined']){$sourceQuarantined=[bool]$row.sourceQuarantined}
                    if($louisStatus -ieq 'complete'){$soloJudgeReviewed++}
                    elseif($sourceActive -and -not $sourceQuarantined){$soloJudgeWaiting++}
                    if($caineStatus -ieq 'complete'){$soloManagerReviewed++}
                    elseif($sourceActive -and -not $sourceQuarantined -and $louisStatus -ieq 'complete'){$soloManagerWaiting++}
                }
            }
        }
    }catch{
        # Dashboard accounting is best-effort and read-only. A malformed backlog
        # must not make the operator dashboard unavailable; managed counts remain.
        $soloWebProduced=0;$soloJudgeReviewed=0;$soloJudgeWaiting=0;$soloManagerReviewed=0;$soloManagerWaiting=0
    }

    $totalWebProduced=[int]$State.webCycleCount+$soloWebProduced
    $learnerProduced=[int]$State.documentSectionCount+$totalWebProduced
    $judgeReviewed=$managedLearnerProduced+$soloJudgeReviewed
    $managerReviewed=0;try{$managerReviewed=[int]$State.managerReviewCount+$soloManagerReviewed}catch{$managerReviewed=$soloManagerReviewed}

    $judgeWaiting=$soloJudgeWaiting;$managerWaiting=$soloManagerWaiting;$pendingWeb=0
    try{
        $pending=@(Get-StreetPendingWebWork -Paths $Paths)
        $pendingWeb=$pending.Count
        foreach($work in $pending){
            $status=[string]$work.status
            if($status -in @('learner-complete','revision-needed','awaiting-louis','awaiting-louis-recheck','awaiting-judge')){$judgeWaiting++}
            # Manager is required for peer-derived work after Judge acceptance. Do
            # not infer Manager debt from total reports; routine reports do not all
            # require a Manager turn.
            if($status -eq 'awaiting-manager'){$managerWaiting++}
            elseif($status -eq 'judge-complete' -and -not[string]::IsNullOrWhiteSpace([string]$work.peerNoteId)){$managerWaiting++}
        }
        foreach($document in @($State.documents)){
            foreach($section in @($document.sections)){
                if([string]$section.status -in @('awaiting-louis','awaiting-louis-recheck')){$judgeWaiting++}
            }
        }
        $completedWork=[int]$State.documentSectionCount+[int]$State.webCycleCount
        $lastManager=0;try{$lastManager=[int]$State.lastManagerReviewedWorkCount}catch{}
        $batchEvery=3;try{$batchEvery=[int](Get-StreetAdvisoryReleaseProfile).LearningManagerReviewEvery}catch{}
        if($batchEvery -gt 0 -and ($completedWork-$lastManager) -ge $batchEvery){$managerWaiting++}
    }catch{}

    $proposalPendingJudge=0;$proposalPendingManager=0;$proposalApproved=0;$peerPending=0
    try{
        $snapshot=Get-StreetEvolutionSnapshot
        foreach($question in @($snapshot.questions)){
            switch([string]$question.status){
                'awaiting-judge'{$proposalPendingJudge++;$judgeWaiting++}
                'awaiting-manager'{$proposalPendingManager++;$managerWaiting++}
                'approved'{$proposalApproved++}
            }
        }
        foreach($note in @($snapshot.peerNotes)){
            if([string]$note.status -in @('unreviewed','deferred')){$peerPending++}
        }
    }catch{}

    return [pscustomobject]@{
        LearnerProduced=$learnerProduced
        ManagedLearnerProduced=$managedLearnerProduced
        TotalWebProduced=$totalWebProduced
        SoloWebProduced=$soloWebProduced
        JudgeReviewed=$judgeReviewed
        SoloJudgeReviewed=$soloJudgeReviewed
        JudgeWaiting=$judgeWaiting
        ManagerReviewed=$managerReviewed
        SoloManagerReviewed=$soloManagerReviewed
        ManagerWaiting=$managerWaiting
        PendingWeb=$pendingWeb
        ProposalPendingJudge=$proposalPendingJudge
        ProposalPendingManager=$proposalPendingManager
        ProposalApproved=$proposalApproved
        PeerPending=$peerPending
    }
}
