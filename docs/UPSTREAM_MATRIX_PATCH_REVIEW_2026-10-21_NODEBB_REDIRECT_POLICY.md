# NodeBB federation redirect-policy patch review

Reviewed upstream commit `6c4692b7cd92e33699e3cfa4fdd9644c21e348df` from
NodeBB. Its ActivityPub fetch path reapplies the federation allow/block policy
after HTTP redirects, since checking only the requested host lets an allowed
peer redirect a request to a blocked domain.

Unfathomably already checked redirect destinations for public-address safety,
bounded redirect count and response size, retained one document budget, and
validated ActivityPub object identity and origin. Those controls do not enforce
the local federation allow/block policy on each redirect hop.

The shared remote-document transport now supports an explicit federation-policy
option. ActivityPub object and block-synchronization fetches enable it; generic
provider and discovery requests leave it disabled. A denied original or
redirected host returns the existing terminal `:forbidden` result before the
next network request. Regression tests were added for both an initially
blocked host and a redirect to a blocked host. Execution is not yet qualified:
the focused Mix test stops while compiling the Unix-only `majic` dependency on
this Windows host because `arpa/inet.h` is unavailable.
