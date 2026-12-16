--------------------- MODULE VaultProtocols ---------------------
EXTENDS Naturals, FiniteSets
CONSTANTS Records, MaxPage
VARIABLES staged, ready, anchor, applied, vault, verified, copy, metadata, uncertain
vars == <<staged, ready, anchor, applied, vault, verified, copy, metadata, uncertain>>
Init == /\ staged = {}
        /\ ready = {}
        /\ anchor = 0
        /\ applied = {}
        /\ vault = "prior"
        /\ verified = FALSE
        /\ copy = FALSE
        /\ metadata = FALSE
        /\ uncertain = FALSE
Stage(r) == /\ r \in Records \ (staged \cup ready)
            /\ staged' = staged \cup {r}
            /\ UNCHANGED <<ready, anchor, applied, vault, verified, copy, metadata, uncertain>>
Publish == /\ staged # {}
           /\ ready' = ready \cup staged
           /\ staged' = {}
           /\ UNCHANGED <<anchor, applied, vault, verified, copy, metadata, uncertain>>
Abort == /\ staged # {}
         /\ staged' = {}
         /\ UNCHANGED <<ready, anchor, applied, vault, verified, copy, metadata, uncertain>>
Sync(expected) == /\ expected = anchor
                  /\ anchor < MaxPage
                  /\ anchor' = anchor + 1
                  /\ applied' = applied \cup {anchor + 1}
                  /\ UNCHANGED <<staged, ready, vault, verified, copy, metadata, uncertain>>
Authenticate == /\ ~verified
                /\ verified' = TRUE
                /\ UNCHANGED <<staged, ready, anchor, applied, vault, copy, metadata, uncertain>>
Restore == /\ verified
           /\ vault = "prior"
           /\ vault' = "replacement"
           /\ UNCHANGED <<staged, ready, anchor, applied, verified, copy, metadata, uncertain>>
Copy == /\ ~copy
        /\ ~metadata
        /\ copy' = TRUE
        /\ UNCHANGED <<staged, ready, anchor, applied, vault, verified, metadata, uncertain>>
CommitUnknown == /\ copy
                 /\ ~metadata
                 /\ metadata' = TRUE
                 /\ uncertain' = TRUE
                 /\ UNCHANGED <<staged, ready, anchor, applied, vault, verified, copy>>
Acknowledge == /\ metadata
               /\ uncertain
               /\ uncertain' = FALSE
               /\ UNCHANGED <<staged, ready, anchor, applied, vault, verified, copy, metadata>>
Compensate == /\ copy
              /\ ~metadata
              /\ ~uncertain
              /\ copy' = FALSE
              /\ UNCHANGED <<staged, ready, anchor, applied, vault, verified, metadata, uncertain>>
Next == \/ \E r \in Records: Stage(r)
        \/ Publish \/ Abort
        \/ \E expected \in 0..MaxPage: Sync(expected)
        \/ Authenticate \/ Restore \/ Copy \/ CommitUnknown \/ Acknowledge \/ Compensate
Spec == Init /\ [][Next]_vars
TypeOK == /\ staged \subseteq Records
          /\ ready \subseteq Records
          /\ anchor \in 0..MaxPage
          /\ applied \subseteq 1..MaxPage
          /\ vault \in {"prior", "replacement"}
          /\ verified \in BOOLEAN
          /\ copy \in BOOLEAN
          /\ metadata \in BOOLEAN
          /\ uncertain \in BOOLEAN
StagingIsolation == staged \intersect ready = {}
CursorAtomic == applied = 1..anchor
RestoreAuthenticated == vault = "replacement" => verified
CheckpointSafe == (metadata \/ uncertain) => copy
=================================================================
