# Upstream matrix source reconciliation, 2026-10-19, batch 60

## Loops

Canonical repository: https://github.com/joinloops/loops-server

Observed main head: 6e3657f2f3452e1d242b4ca9191d7ea225250f65, 2026-10-19.
Thirty-one distinct commits were screened in the window.

Behavior commits reviewed:

- b8f2935fb3cd60292ea5d6aba34a4582bccba594 narrows video and duet database
  transactions so S3 storage is not held inside the row-creation transaction.
  It also removes a relation-wide video-count recount. Unfathomably stores
  uploaded media through its separate media upload path; the relevant upload
  modules contain no Repo transaction around uploader I/O. Local note counters
  already use atomic database increments. No duplicate change was selected.
- 62e8a05d84fcb411050f026abd1939a260657eac adds mutable Loops usernames,
  history/lookup APIs, and old-profile redirection. This is not safely
  transplantable onto local ActivityPub actor IDs, which are stable identities;
  handle mutability needs its own identity and migration design.

Other screened commit SHAs:

6e3657f2f3452e1d242b4ca9191d7ea225250f65,
83f4d3a0a8b5ea121a683920923fbeb417d12871,
718747169336fe5dc8285ce37736bb93760dac29,
f96070a575dd660e30b88c75b3880bc38e100219,
653b8760cb350d6ccbf1b6a31cfbee96a01e9418,
c22027a24e36219812c461ff05adcd24279e1738,
01d4496ac34dc6a043d60c66ff2eb8509d7bf91a,
b42ef1e61fb26eba12eeb0f1c497fc75ec10e9da,
95e67c9b257f59f4c4a8a0af6ac82ef86e05ccfd,
3f8ade99b57c0bbff0d8dcc7783e2747ba5f2c88,
a1db71b059091d825302639c3521bed9b230e7f0,
c08a6dc8391ee30d6797b0f916c473d066187b23,
06275d6ae25eec31aebc706bc08c10293433e5f4,
5f48ebcec1da8b1f61a7ad3f1b39cc0c8c243696,
2624dc1833d3b0f7b2b907eed4ef19cd53d45313,
d89d79b273a5fb7fd8bcb7bf8816d5ad2b6c00ec,
b016c92d66bcad3cfcbb8549beb541fd34e3355f,
1da7e38304b79dd0b990b339c4f49e4ce126a777,
816ebaad2c8248f6f47c5d2bebbd0a815ae7fd02,
4bce768464da2e6d99c8ba794b56d95d90c9b17b,
83e393774db2416ee12318b0a101227614752607,
83d7bc6974fd295c6d594f999171124925618530,
6bb30813784cb9b86230b4182f3a87319b358a3a,
740007bf8b64bb49901566b37fbbff4badc9ea61,
8a3b032af69b13dce92fe6e6da4ba71dfe2cb36c,
393f2b9385f1320995e28525dc53601404589639,
fceef9e462bbb227e8962de33a7ee8055eb0699c,
59fdcbfcd9db9c8bd0a026bab9c4895a01755522,
cf33d559d58fd52e8f87939f5ad10e40e15f072e.

These are dependency updates, lint/merge commits, or package maintenance.
No corresponding Loops framework/runtime dependency was identified for this
BE/FE.

## Other mapped lanes

| Project and canonical source | Window result and disposition |
| --- | --- |
| Mbin, https://github.com/MbinOrg/mbin | One main-branch commit, 9597a5d3685e0e79e538a61fb0b69816da9c852a. It extracts generic flex/grid layout helpers, applies them to rows, and adds notification data attributes used by tests. This is UI/layout and selector maintenance, not ActivityPub behavior; the React FE already has shared layout primitives. No port selected. |
| Ibis, https://github.com/Nutomic/ibis | One commit, 4cf6aba95d3b1a7a2046396c82d18c2c3fc447d5, moves documentation into the repository. No runtime behavior. |
| Wafrn, https://codeberg.org/wafrn/wafrn | The archived GitHub repository points maintainers to Codeberg. The canonical Codeberg main branch has two commits in the window: 0e1d009ac19ffc6a3d81560d7c8567eeb1f86847 (merge) and 33af974d0d1f4230b6733d4347d058227fd8aef1 (CSS fix). No federation behavior. Future source refreshes must use Codeberg, not the archived GitHub mirror. |
| Hubzilla Addons, https://framagit.org/hubzilla/addons | Official repository activity ends 2026-10-11, before this audit window. No in-window commit. |
| XWiki ActivityPub, https://github.com/xwiki-contrib/application-activitypub | Official repository last pushed 2026-09-24. No in-window commit. |
| microblog.pub, https://git.sr.ht/~tsileo/microblog.pub | Used the project's SourceHut repository and official RSS log rather than its GitHub issue mirror. The newest log entries are from 2019; no in-window source changes. |
| Discourse ActivityPub plugin | Its 2026-10-19 head d89d1b0131bbce4dc4102b1409f797be39b41961 changes French locale files only. No behavior change; recorded in the earlier current-head screen and not re-reviewed here. |

## Batch outcome

- Six newly reconciled sources: Loops, Mbin, Ibis, Wafrn, Hubzilla Addons,
  XWiki ActivityPub, and microblog.pub. The previously screened Discourse
  ActivityPub plugin is linked as a deduplicated reference.
- No BE or FE application source, tests, changelog, database, migration
  control, or deployment changed. No tests or lint were run.
- The matrix audit remains in progress. Misskey's separate outbound SafeZip
  writer review and the inaccessible Iceshrimp security patch remain open.

<!-- end of batch 60 -->
