import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]

def text(rel):
    return (ROOT / rel).read_text(encoding='utf-8')

class FinalCandidateF6PortableArgumentForwardingTests(unittest.TestCase):
    def test_u1_does_not_use_powershell_automatic_args_variable(self):
        s = text('Street-Portable-Dashboard.ps1')
        self.assertNotIn('$args=@(', s.lower())
        self.assertNotIn('$args+=', s.lower())

    def test_portable_tool_helper_uses_nonautomatic_parameter_name(self):
        s = text('Street-Portable-Dashboard.ps1')
        helper = s[s.index('function Invoke-PortableTool'):s.index('function Read-PortableRoot')]
        self.assertIn('[string[]]$ToolArguments=@()', helper)
        self.assertIn('-Arguments $ToolArguments', helper)
        self.assertNotIn('[string[]]$Args=', helper)

    def test_u1_explicitly_forwards_refresh_argument_array(self):
        s = text('Street-Portable-Dashboard.ps1')
        u1 = s[s.index("'U1'{"):s.index("'U2'{")]
        self.assertIn("$toolArguments=@('-Destination',$dest,'-RefreshExisting'", u1)
        self.assertIn("Invoke-PortableTool -Relative 'tools/EXPORT-STREET-PORTABLE-RUNTIME.ps1' -ToolArguments $toolArguments", u1)

    def test_pk_uses_same_safe_argument_transport(self):
        s = text('Street-Portable-Dashboard.ps1')
        pk = s[s.index("'PK'{"):s.index("'PC'{")]
        self.assertIn('$toolArguments=@()', pk)
        self.assertIn("Invoke-PortableTool -Relative 'tools/SYNC-STREET-KNOWLEDGE.ps1' -ToolArguments $toolArguments", pk)
        self.assertNotIn('$args', pk.lower())

    def test_static_regression_explains_original_symptom(self):
        s = text('Street-Portable-Dashboard.ps1')
        u1 = s[s.index("'U1'{"):s.index("'U2'{")]
        # Existing-root refresh must be passed by the dashboard so the exporter
        # never prompts for Destination and then loses -RefreshExisting.
        self.assertIn("'-Destination',$dest,'-RefreshExisting'", u1)
        self.assertIn('-ToolArguments $toolArguments', u1)

if __name__ == '__main__':
    unittest.main(verbosity=2)
