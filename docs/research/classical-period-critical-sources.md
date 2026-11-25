# Classical period verdicts — closed vocabulary of critical sources

Date: 2026-11-25. Status: reference. Feeds `odd/tasks/navidrome-music-surface.md`
T9/T10/T11 (the Pansofia period axis of the music library).

## Why this document exists

The library needs one period per classical work, from a closed vocabulary
(Baroque / Classicism / Romanticism today). Deriving it from the composer's
death year is wrong for a specific, demonstrable reason: a composer can move
between periods inside a lifetime. Beethoven is the test case, and the whole
vocabulary below is only usable if it can answer him without lying.

The operator's rule, recorded verbatim in the feature document: the period is a
**critical verdict about one work**, not a function of a date.

## Admission rule

A verdict counts as **nominal** only when it carries all three of:

1. a named **actor** (critic, scholar);
2. a named **publication** (journal, book, label booklet, catalogue);
3. a **date** (year at minimum).

An aggregate of professionals is still an aggregate: "musicologists agree" is
not a verdict, it belongs on the popular axis. Absence of a verdict is data and
is recorded as such, never filled by inference.

## Source classes, strongest first

| Rank | Class | Admissible as verdict | Disqualifier |
|---|---|---|---|
| 1 | Signed scholarly reference article (university press, peer or editorially refereed, with bibliography) | Yes | Unsigned entry; summary that restates a period label without argument |
| 2 | Contemporary criticism with named critic and dated periodical | Yes | Anonymous review; undated clipping; paraphrase with no locator |
| 3 | Composer catalogue or thematic index **with signed period commentary** | Yes, if the essay is signed and dated | Bare work-list with no interpretive text |
| 4 | Conservatory or research-institution reference entry with attributed author | Yes, when author and date are shown | Unattributed institutional page; crowd-sourced wiki |
| 5 | Liner or programme notes with a named author | Yes in principle | Anonymous booklet essay; marketing copy. In practice most labels omit the author, which demotes them to aggregate |
| 6 | Newspaper/magazine criticism with byline and date | Yes | Syndicated copy that hides the original byline or date |
| 7 | Content creators — video essays, podcasts, blogs | **No. Leads only.** | No editorial gate, no immutable version, credentials self-declared, citations point at secondary sources, corrections are invisible |

### Why no content creator can be the source of truth

The class fails every test that makes a verdict auditable: there is no
refereeing, no versioned immutable artifact, no erratum log, and credentials
are self-declared. The operational rule is therefore: a creator may **surface**
a primary source, and the pipeline then cites that primary source. The creator
is recorded as `lead_source`, never as `verdict_source`.

## Test case: is Beethoven Classical or Romantic?

Three named, dated positions that genuinely disagree. This disagreement is the
point; it is not noise to be averaged away.

| Critic | Publication | Date | Verdict | Anchor |
|---|---|---|---|---|
| E.T.A. Hoffmann | *Allgemeine musikalische Zeitung*, Jg. 12 Nr. 40; rev. *Kreisleriana* | 1810 / 1813 | **Romantic** — "he is a purely romantic composer" | AMZ cols. 630–42, 652–59; trans. Locke, *MQ* 3/1: 127–133 |
| Johann Amadeus Wendt | *Über den gegenwärtigen Zustand der Musik* | 1836 | **Classical** — coins *Wiener Klassik* to contrast with Romantic; includes Haydn, Mozart and **early Beethoven** | Wendt 1836; term history confirmed by *Oesterreichisches Musiklexikon* |
| François-Joseph Fétis | *Biographie universelle des musiciens*, vol. 2 | 1837 | **Classical first period** (reverence for Mozart), then independent, then "mystical" | Fétis 1837, vol. 2, p. 110, as cited by Ferraguto 2020 |

Two further positions show the disagreement is per-work, not only per-critic:

| Critic | Publication | Date | Verdict |
|---|---|---|---|
| A.B. Marx | *Berliner allgemeine musikalische Zeitung* 7 | 1830 | Symphony No. 4 "in the same sphere with Mozart" — **Classical** |
| Hector Berlioz | *A travers chants* | c. 1835–40 | Symphony No. 1 "this is not Beethoven" — **Classical**; *Eroica* "antique" in tone |

What the disagreement actually is: Hoffmann gives a **work-level** Romantic
verdict on the Fifth; Wendt draws a **taxonomic** boundary between Classical and
Romantic; Fétis splits the composer into **phases**; Marx and Berlioz assign
**different works** to different periods. Four different scopes. A pipeline that
stores one number has already thrown the answer away.

### Unverified in this pass

- Wendt 1836 full text: only secondary summaries located.
- Plantinga's exact assignment for Op. 67: chapter paywalled.
- Current Grove/Oxford attribution for the Beethoven period entry: not fetched.

## Record shape

A verdict is one row. The record for a work holds an array of them, and no
`consensus` or `winner` field exists.

```json
{
  "work_id": "musicbrainz:work:<uuid>",
  "period_vocabulary": ["Baroque", "Classicism", "Romanticism"],
  "verdicts": [ { "period": "...", "critic": "...", "publication": "...",
                  "date": "YYYY-MM-DD", "scope": "work|composer_phase|taxonomic",
                  "source_class": "...", "source_tier": "T1|T2|T3|S",
                  "quote": "...", "quote_locator": "..." } ],
  "no_verdict": null
}
```

Mandatory for a verdict to count: `period`, `critic`, `publication`, `date`,
`scope`, `source_class`, `quote`, `quote_locator`. When nothing was found:

```json
{ "verdicts": [], "no_verdict": { "reason": "no_nominal_source_found",
  "searched_classes": ["..."], "search_date": "YYYY-MM-DD" } }
```

## What the single-valued `genre` tag may carry

`genre` holds one string. The record can hold a disputed verdict. The honest
options:

| Option | Cost |
|---|---|
| Earliest nominal verdict | Privileges the first voice and ignores later scholarship |
| Latest T1 verdict | Presents a moving target as settled and hides the disagreement |
| **Value plus a policy pointer** | Requires a versioned policy registry, and keeps the tag a single string for consumers. **Chosen.** |
| A "Disputed" sentinel | Breaks the closed vocabulary and machine readability |

Chosen rule: write the resolved period into `genre` **and** the identifier of the
policy that resolved it into `PansofiaPeriodPolicy`. The tag stays one value, the
policy stays auditable, and the full verdict array remains the source of truth.
The tagger never derives a period; it only carries identity until a verdict
exists for that work.

Downstream consequence, accepted: a work with `no_verdict` gets no period and
therefore does not appear in a period smart playlist. Empty is honest; a guessed
period is not.
