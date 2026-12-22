import importlib.util, json, tempfile, unittest
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
spec=importlib.util.spec_from_file_location('qa_runner',Path(__file__).with_name('run_tests.py'));qa=importlib.util.module_from_spec(spec);spec.loader.exec_module(qa)
class RunnerTests(unittest.TestCase):
    def test_performance_thresholds_and_missing_samples(self):
        perf = qa.performance
        self.assertEqual([perf.assess(n, 100) for n in (39,40,60,75,76)],
                         ['healthy','monitor','investigate','investigate','fail'])
        sample = perf.summarize('PLSTACK week main 900000 8372224\nPLBEGIN scale 1000', 'nightly')
        self.assertEqual(sample['stack']['week.main']['budget'], 1008*1024)
        self.assertEqual(sample['lastStarted'], 'scale 1000')
        self.assertIn('Stack budget exceeded: week.main', sample['errors'])
        self.assertIn('Incomplete scale 1000', sample['errors'])
        self.assertTrue(perf.summarize('', 'quick')['errors'])

    def test_performance_selection_and_delta(self):
        perf = qa.performance
        inventory = qa.inventory()
        chosen = perf.selection(inventory)
        with self.assertRaisesRegex(RuntimeError, 'Missing performance coverage'):
            perf.selection([t for t in inventory if t != chosen[0]])
        baseline = perf.summarize('PLPERF quick search 100 5 4 100 200', 'quick')
        current = perf.summarize('PLPERF quick search 100 7 4 100 210', 'quick', baseline)
        self.assertEqual(current['metrics']['search/100']['delta'], 2)
        self.assertIn('Unexpected workload quick', perf.summarize('PLPERF quick search 100 7 4 100 210', 'weekly')['errors'])

    def test_schedule_suite_includes_each_file_and_requires_stress_evidence(self):
        tests = qa.inventory()
        dedicated = [t for t in tests if Path(t['file']).parts[1] == 'Scheduling']
        expected = json.loads((qa.TEST/'Runner'/'layout.json').read_text())['Scheduling']
        self.assertEqual({Path(t['file']).stem for t in dedicated}, set(expected))
        for profile in ('schedule_relocation', 'developer_test_support', 'production_test'):
            selected = qa.select(profile, tests)
            self.assertTrue(all(t in selected for t in dedicated))
        self.assertIn('ScheduleRelocationTests/testRepeatedScheduleRelocationAcrossWeeksAndLibrary',
                      qa.performance.REQUIRED)
        sample = 'PLPERF quick relocate 1000 7 4 100 210'
        self.assertNotIn('Incomplete schedule relocation', qa.performance.summarize(sample, 'quick')['errors'])
        self.assertIn('Incomplete schedule relocation',
                      qa.performance.summarize(sample.replace('1000', '999'), 'quick')['errors'])

    def test_capture_save_does_not_force_keyboard_layout(self):
        # On device, a synchronous responder action nested Today rendering inside Add.
        # Simulator stacks can mask this even when the offending call is present.
        import re
        paths = {
            'App/WorkspaceContentActions.swift': ('addCard', 'saveToolbarCapture'),
            'Features/Capture/NewItemComposer.swift': ('requestCreation', 'commitCreation'),
        }
        for path, names in paths.items():
            source = (qa.ROOT / 'Src' / path).read_text()
            for name in names:
                with self.subTest(method=name):
                    match = re.search(r'^( *)[^\n/]*\bfunc +' + name + r'\s*\(.*?^\1\}', source,
                                      re.MULTILINE | re.DOTALL)
                    self.assertIsNotNone(match, 'Review capture guard after moving or renaming ' + name)
                    body = re.sub(r'//[^\n]*|/\*.*?\*/', '', match.group(), flags=re.DOTALL)
                    self.assertNotRegex(body, r'\b(?:resignFirstResponder|endEditing)\b',
                                        'Leave keyboard dismissal to the composer after saving')


    def test_numbered_outputs_never_overwrite_and_are_race_safe(self):
        with tempfile.TemporaryDirectory() as d:
            p=Path(d);(p/'out_0001').mkdir();(p/'out_0001/evidence').write_text('retained')
            with ThreadPoolExecutor(max_workers=8) as pool:paths=list(pool.map(lambda _:qa.allocate(p),range(12)))
            self.assertEqual(len(set(paths)),12);self.assertEqual((p/'out_0001/evidence').read_text(),'retained')
    def test_inventory_and_every_profile_have_unique_real_methods(self):
        tests=qa.inventory();self.assertGreater(len(tests),800)
        for profile in qa.PROFILES:
            selected=qa.select(profile,tests);self.assertTrue(selected);self.assertTrue(set(t['id'] for t in selected)<=set(t['id'] for t in tests))
        self.assertEqual(qa.select('production_test',tests),tests)
    def test_stability_includes_inline_actor_and_rejects_missing_tests(self):
        inventory = qa.inventory()
        chosen = qa.select('stability_01_03', inventory)
        ids = {t['id'] for t in chosen}
        self.assertEqual(len(ids), 14)
        self.assertTrue(all(Path(t['file']).parent == Path('Test/BugFixes') for t in chosen))
        developer = {t['id'] for t in qa.select('developer_test_support', inventory)}
        self.assertTrue({key for key in ids if '/PlanningTemplateHistoryTests/' in key} <= developer)
        self.assertEqual(len(ids), len(chosen))
        self.assertIn('PlenactTests/PlanningTemplateHistoryTests/testWeekCopyRemapsLocalDescriptionAndReservesDeletedTargets', ids)
        for removed in ids:
            with self.assertRaisesRegex(RuntimeError, 'Missing stability tests'):
                qa.select('stability_01_03', [t for t in inventory if t['id'] != removed])

    def test_stability_04_09_fails_closed(self):
        tests = qa.inventory()
        selected = qa.select('stability_04_09', tests)
        self.assertEqual(len(selected), 26)
        for removed in selected:
            with self.assertRaisesRegex(RuntimeError, 'Missing stability tests'):
                qa.select('stability_04_09', [t for t in tests if t != removed])

    def test_zero_missing_failed_and_skipped_results_fail_closed(self):
        for s in [{},{'result':'Passed','passedTests':0},{'result':'Passed','passedTests':1,'skippedTests':1},{'result':'Failed','passedTests':1,'failedTests':1}]:
            with self.assertRaises(RuntimeError):qa.verify_summary(s,2)
        self.assertEqual(qa.verify_summary({'result':'Passed','passedTests':2},2)['passed'],2)
    def test_manual_evidence_requires_exact_commit_build_and_every_check(self):
        evidence={'commit':'abc','build':'1.8 (10)','reviewedBy':'QA','reviewedAtUTC':'2026-01-01T00:00:00Z','artifactReference':'TestFlight build 10','deviceOSDetails':'Test phone / OS','checks':{key:{'status':'passed','evidence':'Recorded device acceptance'} for key in qa.MANUAL}}
        self.assertEqual(qa.evidence_errors(evidence,'abc','1.8 (10)'),[])
        self.assertTrue(qa.evidence_errors(evidence,'other','1.8 (10)'))
        evidence['checks'][qa.MANUAL[0]]['status']='pending';self.assertTrue(qa.evidence_errors(evidence,'abc','1.8 (10)'))
    def test_failed_commands_preserve_exit_code_and_log(self):
        with tempfile.TemporaryDirectory() as d:
            run=qa.Run(Path(d),10)
            with self.assertRaises(RuntimeError):run.command('failure',[qa.sys.executable,'-c','print("diagnostic");raise SystemExit(7)'])
            self.assertEqual(run.steps[0]['exitCode'],7);self.assertIn('diagnostic',(Path(d)/'failure.log').read_text())
    def test_command_timeout_is_not_a_pass(self):
        import subprocess
        with tempfile.TemporaryDirectory() as d:
            run=qa.Run(Path(d),.05)
            with self.assertRaises(subprocess.TimeoutExpired):run.command('timeout',[qa.sys.executable,'-c','import time;time.sleep(10)'])
            self.assertEqual(run.steps[0]['exitCode'],124)
    def test_reports_escape_html_and_produce_machine_failure(self):
        with tempfile.TemporaryDirectory() as d:
            p=Path(d);qa.finish(p,{'profile':'defense_testing','status':'FAILED','exitCode':1,'blockers':['<private>']},[])
            self.assertIn('&lt;private&gt;',(p/'report.html').read_text());self.assertEqual(json.loads((p/'summary.json').read_text())['exitCode'],1)
            self.assertIn('failures="1"',(p/'gate-junit.xml').read_text())
    def test_plan_reports_are_not_test_passes(self):
        with tempfile.TemporaryDirectory() as d:
            p=Path(d);qa.finish(p,{'profile':'production_test','status':'PLAN_ONLY','exitCode':0,'blockers':[]},[])
            self.assertIn('<skipped', (p/'gate-junit.xml').read_text())
            self.assertIn('native-tests',json.loads((p/'summary.json').read_text())['notRun'])
            self.assertIn('release-notes',json.loads((p/'summary.json').read_text())['notRun'])
    def test_native_timeout_stops_before_xcode_restart(self):
        with tempfile.TemporaryDirectory() as d:
            run=qa.Run(Path(d),15)
            with self.assertRaises(TimeoutError):run.command('native-tests',[qa.sys.executable,'-u','-c','import time; print("exceeded execution time allowance"); time.sleep(10)'])
            self.assertEqual(run.steps[0]['exitCode'],124)
if __name__=='__main__':unittest.main()
