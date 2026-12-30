"""Offline verified receipt reporting tests; never call any service."""
import json
import tempfile
import unittest
from pathlib import Path

import poster
from report_delivery import report
from test_poster import TAG,SHA,fixture

class DeliveryReportTest(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.folder=Path(self.temp.name)
        self.release,self.ref=fixture(self.folder)
        self.release_path=self.folder/'release.json'
        self.release_path.write_text(json.dumps(self.release))
        apk,digest=poster.verify_release(TAG,SHA,self.release,self.ref,self.folder)
        self.path=self.folder/'receipt.json'
        self.receipt=poster.DeliveryReceipt.create(self.path,tag=TAG,commit=SHA,release_id=self.release['id'],apk=apk,digest=digest,run_id=123,run_attempt=1)
        self.args=dict(tag=TAG,commit=SHA,run_id=123,run_attempt=1,attempted='true',skipped='',outcome='failure',artifact_outcome='success')

    def check(self,**changes):
        return report(self.path,self.release_path,**{**self.args,**changes})

    def test_each_checkpoint_has_distinct_truthful_summary(self):
        self.assertIn('No message send',self.check()[0][1])
        self.receipt.bind_peer(-1001)
        self.receipt.mark('banner_pending')
        self.assertIn('Banner delivery is UNKNOWN',self.check()[0][1])
        self.receipt.mark('banner_confirmed',banner_id=21)
        self.assertIn('Banner #21 confirmed',self.check()[0][1])
        self.assertIn('APK send was not initiated',self.check()[0][1])
        self.receipt.mark('apk_pending')
        self.assertIn('APK delivery is UNKNOWN',self.check()[0][1])
        self.receipt.mark('complete',apk_id=22)
        confirmed=self.check(outcome='success')
        self.assertEqual(len(confirmed),1)
        self.assertIn('banner #21 and silent universal APK #22',confirmed[0][1])
        self.assertIn('Do not retry',self.check()[1][1])
        self.assertIn('artifact upload was not confirmed',self.check(outcome='success',artifact_outcome='failure')[1][1])

    def test_missing_corrupt_or_unrelated_receipt_cannot_confirm(self):
        for changes in (dict(run_id=124),dict(commit='b'*40),dict(run_attempt=2)):
            self.assertIn('UNKNOWN',self.check(**changes)[0][1])
        state={**self.receipt.state,'stage':'complete','banner_id':1,'apk_id':2}
        self.path.write_text(json.dumps(state))
        self.assertIn('UNKNOWN',self.check()[0][1])
        self.path.write_text('broken fixture')
        self.assertIn('UNKNOWN',self.check()[0][1])
        self.path.unlink()
        self.assertIn('UNKNOWN',self.check()[0][1])

    def test_skip_is_distinct_from_failed_initialization(self):
        missing=self.check(attempted='',skipped='missing-credentials',outcome='success')
        self.assertEqual(missing[0][0],'warning')
        self.assertIn('not configured',missing[0][1])
        self.assertIn('disabled',self.check(attempted='',skipped='disabled',outcome='success')[0][1])
        self.assertEqual(self.check(attempted='',outcome='skipped')[0][0],'error')


if __name__ == '__main__': unittest.main()
